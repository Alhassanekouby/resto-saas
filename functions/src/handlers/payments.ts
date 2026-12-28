import { onCall, onRequest, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { readSettlement, readOpenSession, orderAmounts, applyPaymentToOrder, restaurantRefOf } from '../lib/settlement';
import {
  recordCashPaymentSchema, initiateMobilePaymentSchema, simulateMobilePaymentSchema, providerNotificationSchema,
} from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { CASH_ROLES } from '../domain/cancellation';
import { feeForPayment } from '../domain/commission';
import {
  assertPayableAmount, assertTip, changeDue, remainingDue, normalizePhone, PaymentError, signPayload, verifySignature,
} from '../domain/payments';
import { getProvider, isEmulator, webhookSecret } from '../payments/provider';
import { localized, translateMessage, languageOf } from '../i18n/translate';

function asHttps(err: unknown): never {
  if (err instanceof PaymentError) throw new HttpsError('failed-precondition', err.message);
  throw err;
}

/** $2 — Encaissement en espèces, total ou partiel (paiement en plusieurs fois). */
export const recordCashPayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(recordCashPaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));

  try {
    return await db.runTransaction(async (tx) => {
      const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
      // L'identifiant du paiement EST la clé d'idempotence : pas de double encaissement.
      const paymentRef = restaurantRef.collection('payments').doc(input.idempotencyKey);
      const existing = await tx.get(paymentRef);
      if (existing.exists) {
        return { paymentId: paymentRef.id, change: existing.get('change'), duplicate: true };
      }
      const reads = await readSettlement(tx, input.companyId, input.restaurantId, input.orderId);
      const session = await readOpenSession(tx, restaurantRef);
      if (reads.order.get('status') === 'cancelled') {
        throw new PaymentError('Cette commande est annulée.');
      }
      const { total, paid, refunded } = orderAmounts(reads.order);
      // Un paiement mobile en attente réserve sa part : pas de trop-perçu s'il aboutit.
      const pendingSum = reads.orderPayments.docs
        .filter((d) => d.get('status') === 'pending')
        .reduce((s, d) => s + Number(d.get('amount')), 0);
      const remaining = remainingDue(total, paid + pendingSum, refunded);
      assertPayableAmount(input.amount, remaining);
      assertTip(input.tip, total);
      // Frais de service plateforme : perçus avec le paiement qui solde la commande.
      const fee = pendingFee(reads.orderPayments.docs, reads.order, input.amount === remaining);
      const change = changeDue(input.amount + fee, input.tendered, input.tip);

      tx.set(paymentRef, {
        id: paymentRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        orderId: input.orderId,
        orderNumber: reads.order.get('displayNumber'),
        method: 'cash',
        amount: input.amount,
        tip: input.tip,
        fee,
        tendered: input.tendered ?? input.amount + input.tip + fee,
        change,
        currency: reads.order.get('currency'),
        status: 'succeeded',
        refundedAmount: 0,
        cashSessionId: session.id,
        createdBy: caller.uid,
        createdAt: FieldValue.serverTimestamp(),
        confirmedAt: FieldValue.serverTimestamp(),
      });
      const result = applyPaymentToOrder(tx, reads,
        { id: paymentRef.id, method: 'cash', amount: input.amount, change, tip: input.tip, fee }, caller.uid);
      writeAudit(tx, {
        companyId: input.companyId, action: 'payment.cash_recorded', actor: caller,
        targetType: 'payment', targetId: paymentRef.id,
        details: { orderId: input.orderId, amount: input.amount, change, tip: input.tip, fee },
      });
      return { paymentId: paymentRef.id, change, fee, ...result };
    });
  } catch (err) {
    return asHttps(err);
  }
}));

/**
 * $1 — Demande de paiement mobile money. Le paiement reste « en attente »
 * jusqu'à la notification signée du prestataire.
 */
export const initiateMobilePayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(initiateMobilePaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));

  let phone: string;
  try {
    phone = normalizePhone(input.phone);
  } catch (err) {
    return asHttps(err);
  }
  let provider;
  try {
    provider = getProvider();
  } catch {
    throw new HttpsError('unavailable', 'Le paiement mobile money n\'est pas encore activé.');
  }

  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const paymentRef = restaurantRef.collection('payments').doc(input.idempotencyKey);

  let created: { currency: string; charged: number } | null = null;
  try {
    created = await db.runTransaction(async (tx) => {
      const existing = await tx.get(paymentRef);
      if (existing.exists) return null;
      const reads = await readSettlement(tx, input.companyId, input.restaurantId, input.orderId);
      const session = await readOpenSession(tx, restaurantRef);
      if (reads.order.get('status') === 'cancelled') throw new PaymentError('Cette commande est annulée.');
      const { total, paid, refunded } = orderAmounts(reads.order);
      // Les paiements déjà en attente comptent aussi : on ne demande pas deux fois la même somme.
      const pendingSum = reads.orderPayments.docs
        .filter((d) => d.get('status') === 'pending')
        .reduce((s, d) => s + Number(d.get('amount')), 0);
      const remaining = remainingDue(total, paid + pendingSum, refunded);
      assertPayableAmount(input.amount, remaining);
      assertTip(input.tip, total);
      const fee = pendingFee(reads.orderPayments.docs, reads.order, input.amount === remaining);
      const currency = String(reads.order.get('currency'));
      tx.set(paymentRef, {
        id: paymentRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        orderId: input.orderId,
        orderNumber: reads.order.get('displayNumber'),
        method: input.method,
        amount: input.amount,
        tip: input.tip,
        fee,
        // Somme prélevée sur le compte mobile money : addition + pourboire + frais de service.
        chargedAmount: input.amount + input.tip + fee,
        change: 0,
        currency,
        // Seuls les 4 derniers chiffres sont conservés (minimisation des données).
        phoneMasked: `••••${phone.slice(-4)}`,
        provider: provider.name,
        providerRef: null,
        status: 'pending',
        refundedAmount: 0,
        cashSessionId: session.id,
        createdBy: caller.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      writeAudit(tx, {
        companyId: input.companyId, action: 'payment.mobile_initiated', actor: caller,
        targetType: 'payment', targetId: paymentRef.id,
        details: { orderId: input.orderId, amount: input.amount, tip: input.tip, method: input.method },
      });
      return { currency, charged: input.amount + input.tip + fee };
    });
  } catch (err) {
    return asHttps(err);
  }

  if (!created) {
    const snap = await paymentRef.get();
    return { paymentId: paymentRef.id, status: snap.get('status'), duplicate: true };
  }

  try {
    const res = await provider.initiate({
      paymentId: paymentRef.id, amount: created.charged, currency: created.currency, phone, method: input.method,
    });
    await paymentRef.update({ providerRef: res.providerRef, updatedAt: FieldValue.serverTimestamp() });
    return {
      paymentId: paymentRef.id,
      status: 'pending',
      instructions: translateMessage(languageOf(request.data), res.instructions),
    };
  } catch {
    await paymentRef.update({ status: 'failed', failureReason: 'provider_unreachable', updatedAt: FieldValue.serverTimestamp() });
    throw new HttpsError('unavailable', 'Le prestataire n\'a pas répondu. Le paiement est annulé, réessayez.');
  }
}));

/**
 * Traitement d'une notification du prestataire, après vérification de la
 * signature. Idempotent : une notification reçue deux fois n'encaisse qu'une fois.
 */
export async function processProviderNotification(rawBody: string, signature: string | undefined) {
  if (!verifySignature(webhookSecret(), rawBody, signature)) {
    return { httpStatus: 401, body: { error: 'Signature invalide.' } };
  }
  let parsed;
  try {
    parsed = providerNotificationSchema.parse(JSON.parse(rawBody));
  } catch {
    return { httpStatus: 400, body: { error: 'Notification illisible.' } };
  }
  const n = parsed;
  const restaurantRef = restaurantRefOf(n.companyId, n.restaurantId);
  const paymentRef = restaurantRef.collection('payments').doc(n.paymentId);

  const outcome = await db.runTransaction(async (tx) => {
    const payment = await tx.get(paymentRef);
    if (!payment.exists) return { httpStatus: 404, body: { error: 'Paiement inconnu.' } };
    if (payment.get('status') !== 'pending') {
      return { httpStatus: 200, body: { status: payment.get('status'), duplicate: true } };
    }
    const charged = Number(payment.get('chargedAmount') ?? payment.get('amount'));
    if (payment.get('providerRef') !== n.providerRef || charged !== n.amount) {
      return { httpStatus: 409, body: { error: 'La notification ne correspond pas au paiement.' } };
    }
    const reads = await readSettlement(tx, n.companyId, n.restaurantId, String(payment.get('orderId')));
    const actor = { uid: `provider:${payment.get('provider')}` };
    if (n.status === 'failed') {
      tx.update(paymentRef, { status: 'failed', failedAt: FieldValue.serverTimestamp() });
      writeAudit(tx, { companyId: n.companyId, action: 'payment.mobile_failed', actor, targetType: 'payment', targetId: paymentRef.id });
      return { httpStatus: 200, body: { status: 'failed' } };
    }
    tx.update(paymentRef, { status: 'succeeded', confirmedAt: FieldValue.serverTimestamp() });
    const tip = Number(payment.get('tip') ?? 0);
    const fee = Number(payment.get('fee') ?? 0);
    const result = applyPaymentToOrder(tx, reads,
      { id: paymentRef.id, method: String(payment.get('method')), amount: n.amount - tip - fee, tip, fee }, actor.uid);
    writeAudit(tx, {
      companyId: n.companyId, action: 'payment.mobile_confirmed', actor, targetType: 'payment', targetId: paymentRef.id,
      details: { orderId: payment.get('orderId'), amount: n.amount - tip - fee, tip, fee },
    });
    return { httpStatus: 200, body: { status: 'succeeded', ...result } };
  });
  return outcome;
}

/** Point d'entrée HTTP appelé par le prestataire (Orange Money, MTN MoMo…). */
export const paymentWebhook = onRequest(async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).send('Méthode non autorisée');
    return;
  }
  const rawBody = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body);
  const out = await processProviderNotification(rawBody, req.get('x-signature') ?? undefined);
  res.status(out.httpStatus).json(out.body);
});

/**
 * Émulateur uniquement — joue le rôle du prestataire : fabrique une
 * notification signée et la fait passer par le MÊME traitement que le webhook.
 */
export const simulateMobilePayment = onCall(callableOptions, localized(async (request) => {
  if (!isEmulator()) throw new HttpsError('permission-denied', 'Simulation disponible uniquement en développement.');
  const caller = requireCaller(request);
  const input = parseInput(simulateMobilePaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  const payment = await restaurantRefOf(input.companyId, input.restaurantId).collection('payments').doc(input.paymentId).get();
  if (!payment.exists) throw new HttpsError('not-found', 'Paiement introuvable.');
  const rawBody = JSON.stringify({
    companyId: input.companyId,
    restaurantId: input.restaurantId,
    paymentId: input.paymentId,
    providerRef: payment.get('providerRef'),
    status: input.outcome,
    amount: Number(payment.get('chargedAmount') ?? payment.get('amount')),
  });
  const out = await processProviderNotification(rawBody, signPayload(webhookSecret(), rawBody));
  if (out.httpStatus !== 200) throw new HttpsError('failed-precondition', String((out.body as { error?: string }).error));
  return out.body;
}));

/** Part de frais de service plateforme à percevoir avec ce paiement. */
function pendingFee(
  payments: FirebaseFirestore.QueryDocumentSnapshot[], order: FirebaseFirestore.DocumentSnapshot, settlesOrder: boolean,
): number {
  return feeForPayment({
    settlesOrder,
    feeTotal: Number(order.get('platformFee') ?? 0),
    feePaid: Number(order.get('platformFeePaid') ?? 0),
    feePending: payments.filter((d) => d.get('status') === 'pending').reduce((t, d) => t + Number(d.get('fee') ?? 0), 0),
  });
}
