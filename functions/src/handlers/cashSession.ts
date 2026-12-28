import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { restaurantRefOf } from '../lib/settlement';
import { openCashSessionSchema, closeCashSessionSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { CASH_ROLES } from '../domain/cancellation';
import { closeSessionReport, SessionMovement, PaymentMethod } from '../domain/payments';
import { businessDate } from '../domain/orders';
import { localized } from '../i18n/translate';

/** $3 — Ouverture de caisse avec un fond de caisse compté. Une seule caisse ouverte par établissement. */
export const openCashSession = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(openCashSessionSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const stateRef = restaurantRef.collection('cash_state').doc('main');

  return db.runTransaction(async (tx) => {
    const [state, restaurant] = await tx.getAll(stateRef, restaurantRef);
    if (state.exists && state.get('openSessionId')) {
      throw new HttpsError('failed-precondition', 'Une caisse est déjà ouverte.');
    }
    const sessionRef = restaurantRef.collection('cash_sessions').doc();
    const timezone = String(restaurant.get('timezone') ?? 'UTC');
    tx.set(sessionRef, {
      id: sessionRef.id,
      companyId: input.companyId,
      restaurantId: input.restaurantId,
      status: 'open',
      businessDate: businessDate(new Date(), timezone),
      currency: String(restaurant.get('currency') ?? ''),
      openingFloat: input.openingFloat,
      openedBy: caller.uid,
      openedAt: FieldValue.serverTimestamp(),
    });
    tx.set(stateRef, { openSessionId: sessionRef.id, updatedAt: FieldValue.serverTimestamp() });
    writeAudit(tx, {
      companyId: input.companyId, action: 'cash_session.opened', actor: caller,
      targetType: 'cash_session', targetId: sessionRef.id,
      details: { restaurantId: input.restaurantId, openingFloat: input.openingFloat },
    });
    return { sessionId: sessionRef.id };
  });
}));

/**
 * $3 / scénario 21 — Clôture : comptage des espèces, calcul de l'écart,
 * rapport du jour. Une session clôturée est définitive et non modifiable.
 */
export const closeCashSession = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(closeCashSessionSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const sessionRef = restaurantRef.collection('cash_sessions').doc(input.sessionId);
  const stateRef = restaurantRef.collection('cash_state').doc('main');

  return db.runTransaction(async (tx) => {
    const session = await tx.get(sessionRef);
    if (!session.exists) throw new HttpsError('not-found', 'Session de caisse introuvable.');
    if (session.get('status') !== 'open') {
      throw new HttpsError('failed-precondition', 'Cette caisse est déjà clôturée.');
    }
    const payments = await tx.get(restaurantRef.collection('payments').where('cashSessionId', '==', input.sessionId));
    const refunds = await tx.get(restaurantRef.collection('refunds').where('cashSessionId', '==', input.sessionId));

    const pending = payments.docs.filter((d) => d.get('status') === 'pending');
    if (pending.length > 0) {
      throw new HttpsError('failed-precondition',
        `${pending.length} paiement(s) mobile money en attente : attendez leur confirmation ou leur échec.`);
    }
    const movements: SessionMovement[] = [
      ...payments.docs.filter((d) => d.get('status') === 'succeeded').map((d) => ({
        method: d.get('method') as PaymentMethod, kind: 'payment' as const, amount: Number(d.get('amount')),
        tip: Number(d.get('tip') ?? 0),
        fee: Number(d.get('fee') ?? 0),
      })),
      ...refunds.docs.map((d) => ({
        method: d.get('method') as PaymentMethod, kind: 'refund' as const, amount: Number(d.get('amount')),
      })),
    ];
    const report = closeSessionReport(Number(session.get('openingFloat') ?? 0), movements, input.countedCash);

    tx.update(sessionRef, {
      status: 'closed',
      report,
      countedCash: input.countedCash,
      difference: report.difference,
      closingNote: input.note || null,
      closedBy: caller.uid,
      closedAt: FieldValue.serverTimestamp(),
    });
    tx.set(stateRef, { openSessionId: null, lastClosedSessionId: sessionRef.id, updatedAt: FieldValue.serverTimestamp() });
    writeAudit(tx, {
      companyId: input.companyId, action: 'cash_session.closed', actor: caller,
      targetType: 'cash_session', targetId: sessionRef.id,
      details: { restaurantId: input.restaurantId, expectedCash: report.expectedCash, countedCash: input.countedCash, difference: report.difference },
    });
    return { sessionId: sessionRef.id, report };
  });
}));
