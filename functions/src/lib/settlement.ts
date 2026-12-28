/**
 * Outils partagés par les fonctions de paiement.
 * Dans une transaction Firestore, toutes les lectures doivent précéder
 * les écritures : on lit donc tout d'abord (readSettlement), puis on écrit
 * (applyPaymentToOrder).
 */
import { DocumentReference, DocumentSnapshot, FieldValue, QuerySnapshot, Transaction } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { db } from './firebase';
import { businessDate } from '../domain/orders';
import { paymentStatusOf } from '../domain/payments';
import { buildReceipt, receiptNumber, ReceiptOrder, ReceiptPayment } from '../domain/receipt';
import { paymentDelta, paidOrderDelta, mergeDeltas, PaidLine } from '../domain/stats';
import { addDailyStats } from './stats';

export function restaurantRefOf(companyId: string, restaurantId: string): DocumentReference {
  return db.collection('companies').doc(companyId).collection('restaurants').doc(restaurantId);
}

export interface SettlementReads {
  restaurantRef: DocumentReference;
  company: DocumentSnapshot;
  restaurant: DocumentSnapshot;
  order: DocumentSnapshot;
  orderPayments: QuerySnapshot;
  receiptCounter: DocumentSnapshot;
  receiptYear: string;
  /** Jour d'activité (AAAA-MM-JJ) dans le fuseau de l'établissement. */
  day: string;
}

export async function readSettlement(
  tx: Transaction, companyId: string, restaurantId: string, orderId: string,
): Promise<SettlementReads> {
  const restaurantRef = restaurantRefOf(companyId, restaurantId);
  const [company, restaurant, order] = await tx.getAll(
    db.collection('companies').doc(companyId),
    restaurantRef,
    restaurantRef.collection('orders').doc(orderId),
  );
  if (!order.exists) throw new HttpsError('not-found', 'Commande introuvable.');
  if (!restaurant.exists) throw new HttpsError('not-found', 'Établissement introuvable.');
  const timezone = String(restaurant.get('timezone') ?? 'UTC');
  const day = businessDate(new Date(), timezone);
  const receiptYear = day.slice(0, 4);
  const orderPayments = await tx.get(restaurantRef.collection('payments').where('orderId', '==', orderId));
  const receiptCounter = await tx.get(restaurantRef.collection('counters').doc(`receipts-${receiptYear}`));
  return { restaurantRef, company, restaurant, order, orderPayments, receiptCounter, receiptYear, day };
}

/** Lit la session de caisse ouverte de l'établissement ; erreur s'il n'y en a pas. */
export async function readOpenSession(tx: Transaction, restaurantRef: DocumentReference): Promise<DocumentSnapshot> {
  const state = await tx.get(restaurantRef.collection('cash_state').doc('main'));
  const sessionId = state.exists ? state.get('openSessionId') : null;
  if (!sessionId) {
    throw new HttpsError('failed-precondition', 'Aucune caisse ouverte. Ouvrez la caisse avant d\'encaisser.');
  }
  const session = await tx.get(restaurantRef.collection('cash_sessions').doc(String(sessionId)));
  if (!session.exists || session.get('status') !== 'open') {
    throw new HttpsError('failed-precondition', 'La session de caisse n\'est plus ouverte.');
  }
  return session;
}

export function orderAmounts(order: DocumentSnapshot) {
  const total = Number(order.get('total') ?? 0);
  const paid = Number(order.get('paidAmount') ?? 0);
  const refunded = Number(order.get('refundedAmount') ?? 0);
  return { total, paid, refunded };
}

/**
 * Ajoute un paiement réussi à la commande et, si elle est désormais
 * soldée, émet le ticket (numéro séquentiel, contenu figé).
 * Scénario 12 : seul paymentStatus change, jamais le statut de préparation.
 */
export function applyPaymentToOrder(
  tx: Transaction, reads: SettlementReads, payment: ReceiptPayment, uid: string,
): { paymentStatus: string; receiptNumber: string | null } {
  const { total, paid, refunded } = orderAmounts(reads.order);
  const newPaid = paid + payment.amount;
  const paymentStatus = paymentStatusOf(total, newPaid, refunded);
  const update: Record<string, unknown> = {
    paidAmount: newPaid,
    paymentStatus,
    updatedAt: FieldValue.serverTimestamp(),
  };
  if (payment.tip && payment.tip > 0) update.tipTotal = FieldValue.increment(payment.tip);
  if (payment.fee && payment.fee > 0) {
    update.platformFeePaid = FieldValue.increment(payment.fee);
    // Registre des commissions de l'éditeur : une ligne par paiement.
    tx.set(db.collection('commissions').doc(payment.id), {
      companyId: reads.restaurantRef.parent.parent!.id,
      companyName: String(reads.company.get('commercialName') ?? ''),
      restaurantId: reads.restaurantRef.id,
      restaurantName: String(reads.restaurant.get('name') ?? ''),
      orderId: reads.order.id,
      orderNumber: reads.order.get('displayNumber') ?? null,
      paymentId: payment.id,
      method: payment.method,
      currency: String(reads.order.get('currency') ?? ''),
      orderTotal: total,
      amount: payment.fee,
      businessDate: reads.day,
      status: 'collected',
      remittanceId: null,
      createdAt: FieldValue.serverTimestamp(),
    });
  }

  let number: string | null = reads.order.get('receiptNumber') ?? null;
  // R1 — Statistiques du jour : chiffre d'affaires par moyen de paiement,
  // et ventes par produit quand la commande est soldée.
  let delta = paymentDelta(payment.method, payment.amount, payment.tip ?? 0, payment.fee ?? 0);
  if (paymentStatus === 'paid' && !number) {
    const lines = ((reads.order.get('lines') as PaidLine[] | undefined) ?? []).map((l) => ({
      productId: String(l.productId), name: String(l.name), quantity: Number(l.quantity), lineTotal: Number(l.lineTotal),
    }));
    delta = mergeDeltas(delta, paidOrderDelta(total, Number(reads.order.get('vatTotal') ?? 0), lines));
  }
  addDailyStats(tx, reads.restaurantRef, reads.day, delta);
  if (paymentStatus === 'paid' && !number) {
    const sequence = (reads.receiptCounter.exists ? Number(reads.receiptCounter.get('value')) : 0) + 1;
    number = receiptNumber(reads.receiptYear, sequence);
    const succeeded: ReceiptPayment[] = reads.orderPayments.docs
      .filter((d) => d.get('status') === 'succeeded' && d.id !== payment.id)
      .map((d) => ({
        id: d.id, method: String(d.get('method')), amount: Number(d.get('amount')),
        change: Number(d.get('change') ?? 0), tip: Number(d.get('tip') ?? 0), fee: Number(d.get('fee') ?? 0),
      }));
    succeeded.push(payment);
    const c = reads.company;
    const r = reads.restaurant;
    const receipt = buildReceipt(
      {
        legalName: String(c.get('legalName') ?? ''),
        commercialName: c.get('commercialName'),
        taxIdLabel: String(c.get('taxIdLabel') ?? ''),
        taxId: String(c.get('taxId') ?? ''),
        rccm: String(c.get('rccm') ?? ''),
        registryLabel: c.get('registryLabel') ?? 'RCCM',
        headOfficeAddress: c.get('headOfficeAddress'),
      },
      { name: String(r.get('name') ?? ''), address: r.get('address'), phone: r.get('phone') },
      { id: reads.order.id, ...(reads.order.data() as Omit<ReceiptOrder, 'id'>) },
      succeeded,
      number,
      new Date().toISOString(),
    );
    tx.set(reads.restaurantRef.collection('counters').doc(`receipts-${reads.receiptYear}`), {
      value: sequence, updatedAt: FieldValue.serverTimestamp(),
    });
    tx.set(reads.restaurantRef.collection('receipts').doc(reads.order.id), {
      ...receipt,
      companyId: reads.restaurantRef.parent.parent!.id,
      restaurantId: reads.restaurantRef.id,
      issuedBy: uid,
      createdAt: FieldValue.serverTimestamp(),
    });
    update.receiptNumber = number;
    update.paidAt = FieldValue.serverTimestamp();
  }
  tx.update(reads.order.ref, update);
  return { paymentStatus, receiptNumber: number };
}
