import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { restaurantRefOf, readOpenSession, orderAmounts } from '../lib/settlement';
import { refundPaymentSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { canRefund, CASH_ROLES } from '../domain/cancellation';
import { assertRefundable, paymentStatusOf, PaymentError } from '../domain/payments';
import { businessDate } from '../domain/orders';
import { refundDelta } from '../domain/stats';
import { addDailyStats } from '../lib/stats';
import { localized } from '../i18n/translate';

/**
 * $4 / scénarios 20 et 23 — Remboursement total ou partiel d'un paiement,
 * par un responsable, avec motif obligatoire, tracé au journal d'audit.
 * Le remboursement sort de la caisse ouverte (espèces) ou repasse par le
 * prestataire (mobile money : immédiat avec le prestataire simulé).
 */
export const refundPayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(refundPaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  enforce(canRefund(caller.claims.role));
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const paymentRef = restaurantRef.collection('payments').doc(input.paymentId);
  const refundRef = restaurantRef.collection('refunds').doc(input.idempotencyKey);

  try {
    return await db.runTransaction(async (tx) => {
      const existing = await tx.get(refundRef);
      if (existing.exists) return { refundId: refundRef.id, duplicate: true };
      const payment = await tx.get(paymentRef);
      if (!payment.exists) throw new HttpsError('not-found', 'Paiement introuvable.');
      if (payment.get('status') !== 'succeeded') {
        throw new PaymentError('Seul un paiement encaissé peut être remboursé.');
      }
      const orderRef = restaurantRef.collection('orders').doc(String(payment.get('orderId')));
      const order = await tx.get(orderRef);
      const session = await readOpenSession(tx, restaurantRef);
      const restaurant = await tx.get(restaurantRef);
      const alreadyRefunded = Number(payment.get('refundedAmount') ?? 0);
      assertRefundable(input.amount, Number(payment.get('amount')), alreadyRefunded);

      const { total, paid, refunded } = orderAmounts(order);
      const newRefunded = refunded + input.amount;
      const method = String(payment.get('method'));

      tx.set(refundRef, {
        id: refundRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        paymentId: paymentRef.id,
        orderId: orderRef.id,
        orderNumber: order.get('displayNumber'),
        method,
        amount: input.amount,
        currency: payment.get('currency'),
        reason: input.reason,
        status: 'succeeded',
        cashSessionId: session.id,
        createdBy: caller.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      tx.update(paymentRef, { refundedAmount: alreadyRefunded + input.amount, updatedAt: FieldValue.serverTimestamp() });
      tx.update(orderRef, {
        refundedAmount: newRefunded,
        paymentStatus: paymentStatusOf(total, paid, newRefunded),
        updatedAt: FieldValue.serverTimestamp(),
      });
      addDailyStats(tx, restaurantRef, businessDate(new Date(), String(restaurant.get('timezone') ?? 'UTC')),
        refundDelta(method, input.amount));
      writeAudit(tx, {
        companyId: input.companyId, action: 'payment.refunded', actor: caller,
        targetType: 'payment', targetId: paymentRef.id,
        details: { orderId: orderRef.id, amount: input.amount, method, reason: input.reason },
      });
      return { refundId: refundRef.id, paymentStatus: paymentStatusOf(total, paid, newRefunded) };
    });
  } catch (err) {
    if (err instanceof PaymentError) throw new HttpsError('failed-precondition', err.message);
    throw err;
  }
}));
