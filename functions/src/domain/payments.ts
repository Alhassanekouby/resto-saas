/**
 * Paiements, remboursements et caisse (modules 10 et 11).
 * Tous les montants sont des entiers dans l'unité de la devise (GNF, XOF).
 */
import { createHmac, timingSafeEqual } from 'crypto';

export const PAYMENT_METHODS = ['cash', 'orange_money', 'mtn_momo'] as const;
export type PaymentMethod = (typeof PAYMENT_METHODS)[number];
export const MOBILE_METHODS = ['orange_money', 'mtn_momo'] as const;
export type MobileMethod = (typeof MOBILE_METHODS)[number];

export type PaymentStatus = 'unpaid' | 'partially_paid' | 'paid' | 'partially_refunded' | 'refunded';

export class PaymentError extends Error {}

/**
 * Scénario 12 — Le statut de paiement est indépendant du statut de
 * préparation : il ne dépend que des montants encaissés et remboursés.
 */
export function paymentStatusOf(total: number, paid: number, refunded: number): PaymentStatus {
  const net = paid - refunded;
  if (refunded > 0) return net > 0 ? 'partially_refunded' : 'refunded';
  if (net >= total && total > 0) return 'paid';
  if (net > 0) return 'partially_paid';
  return 'unpaid';
}

/** Reste à payer sur une commande. */
export function remainingDue(total: number, paid: number, refunded: number): number {
  return Math.max(0, total - (paid - refunded));
}

/** Scénario 13 — Paiement en plusieurs fois : chaque montant doit tenir dans le reste dû. */
export function assertPayableAmount(amount: number, remaining: number): void {
  if (!Number.isInteger(amount) || amount <= 0) {
    throw new PaymentError('Le montant doit être un entier positif.');
  }
  if (remaining <= 0) {
    throw new PaymentError('Cette commande est déjà entièrement payée.');
  }
  if (amount > remaining) {
    throw new PaymentError(`Le montant dépasse le reste à payer (${remaining}).`);
  }
}

/** Monnaie à rendre pour un paiement en espèces. */
export function changeDue(amount: number, tendered: number | undefined): number {
  if (tendered === undefined) return 0;
  if (!Number.isInteger(tendered) || tendered < amount) {
    throw new PaymentError('Le montant reçu est inférieur au montant à payer.');
  }
  return tendered - amount;
}

/** Un remboursement ne dépasse jamais ce qui reste remboursable sur le paiement. */
export function assertRefundable(amount: number, paymentAmount: number, alreadyRefunded: number): void {
  if (!Number.isInteger(amount) || amount <= 0) {
    throw new PaymentError('Le montant du remboursement doit être un entier positif.');
  }
  if (amount > paymentAmount - alreadyRefunded) {
    throw new PaymentError(`Remboursement maximum : ${paymentAmount - alreadyRefunded}.`);
  }
}

export interface SessionMovement {
  method: PaymentMethod;
  kind: 'payment' | 'refund';
  amount: number;
}

export interface SessionReport {
  openingFloat: number;
  totalsByMethod: Record<PaymentMethod, number>;
  cashIn: number;
  cashOut: number;
  expectedCash: number;
  countedCash: number;
  difference: number;
  paymentsCount: number;
  refundsCount: number;
}

/**
 * Scénario 21 — Clôture de caisse : espèces attendues = fond de caisse
 * + encaissements en espèces − remboursements en espèces.
 * L'écart est compté moins attendu (négatif = il manque de l'argent).
 */
export function closeSessionReport(
  openingFloat: number,
  movements: SessionMovement[],
  countedCash: number,
): SessionReport {
  if (!Number.isInteger(countedCash) || countedCash < 0) {
    throw new PaymentError('Le montant compté doit être un entier positif ou nul.');
  }
  const totalsByMethod = { cash: 0, orange_money: 0, mtn_momo: 0 } as Record<PaymentMethod, number>;
  let cashIn = 0;
  let cashOut = 0;
  for (const m of movements) {
    const signed = m.kind === 'payment' ? m.amount : -m.amount;
    totalsByMethod[m.method] += signed;
    if (m.method === 'cash') {
      if (m.kind === 'payment') cashIn += m.amount;
      else cashOut += m.amount;
    }
  }
  const expectedCash = openingFloat + cashIn - cashOut;
  return {
    openingFloat,
    totalsByMethod,
    cashIn,
    cashOut,
    expectedCash,
    countedCash,
    difference: countedCash - expectedCash,
    paymentsCount: movements.filter((m) => m.kind === 'payment').length,
    refundsCount: movements.filter((m) => m.kind === 'refund').length,
  };
}

/** Numéro de téléphone mobile money (format international, chiffres seulement). */
export function normalizePhone(input: string): string {
  const digits = input.replace(/[\s.-]/g, '');
  if (!/^\+?\d{8,15}$/.test(digits)) {
    throw new PaymentError('Numéro de téléphone invalide.');
  }
  return digits.startsWith('+') ? digits : `+${digits}`;
}

/** Signature HMAC-SHA256 des notifications du prestataire (webhook). */
export function signPayload(secret: string, rawBody: string): string {
  return createHmac('sha256', secret).update(rawBody).digest('hex');
}

export function verifySignature(secret: string, rawBody: string, signature: string | undefined): boolean {
  if (!signature) return false;
  const expected = Buffer.from(signPayload(secret, rawBody), 'hex');
  const given = Buffer.from(signature, 'hex');
  return given.length === expected.length && timingSafeEqual(given, expected);
}
