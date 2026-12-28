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
export function changeDue(amount: number, tendered: number | undefined, tip = 0): number {
  if (tendered === undefined) return 0;
  if (!Number.isInteger(tendered) || tendered < amount + tip) {
    throw new PaymentError('Le montant reçu est inférieur au montant à payer.');
  }
  return tendered - amount - tip;
}

/**
 * Pourboire : facultatif, versé en plus de l'addition. Il n'entre ni dans
 * le chiffre d'affaires ni dans la TVA ; il est suivi à part (caisse,
 * ticket, tableau de bord). Plafonné au montant de l'addition, pour éviter
 * une faute de frappe.
 */
export function assertTip(tip: number, billTotal: number): void {
  if (!Number.isInteger(tip) || tip < 0) throw new PaymentError('Pourboire invalide.');
  if (tip > billTotal) {
    throw new PaymentError(`Pourboire trop élevé (maximum : ${billTotal}).`);
  }
}

/** Suggestions de pourboire (pourcentages) appliquées à un montant, arrondies à l'unité. */
export function tipSuggestions(amount: number, percents: number[]): { percent: number; tip: number; total: number }[] {
  return percents
    .filter((p) => Number.isFinite(p) && p > 0 && p <= 100)
    .map((percent) => {
      const tip = Math.round((amount * percent) / 100);
      return { percent, tip, total: amount + tip };
    });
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
  /** Pourboire encaissé avec ce paiement (en plus de l'addition). */
  tip?: number;
  /** Frais de service plateforme encaissés avec ce paiement (dus à l'éditeur). */
  fee?: number;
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
  /** Pourboires par moyen de paiement ; ceux en espèces sont dans le tiroir. */
  tipsByMethod: Record<PaymentMethod, number>;
  tipsTotal: number;
  /** Commissions de la plateforme perçues, à reverser à l'éditeur. */
  platformFeesByMethod: Record<PaymentMethod, number>;
  platformFeesTotal: number;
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
  const tipsByMethod = { cash: 0, orange_money: 0, mtn_momo: 0 } as Record<PaymentMethod, number>;
  const feesByMethod = { cash: 0, orange_money: 0, mtn_momo: 0 } as Record<PaymentMethod, number>;
  for (const m of movements) {
    if (m.kind === 'payment' && m.tip) tipsByMethod[m.method] += m.tip;
    if (m.kind === 'payment' && m.fee) feesByMethod[m.method] += m.fee;
    const signed = m.kind === 'payment' ? m.amount : -m.amount;
    totalsByMethod[m.method] += signed;
    if (m.method === 'cash') {
      if (m.kind === 'payment') cashIn += m.amount;
      else cashOut += m.amount;
    }
  }
  // Les pourboires en espèces sont dans le tiroir : ils sont attendus aussi.
  // Pourboires et commissions perçus en espèces : aussi dans le tiroir.
  const expectedCash = openingFloat + cashIn + tipsByMethod.cash + feesByMethod.cash - cashOut;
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
    tipsByMethod,
    tipsTotal: tipsByMethod.cash + tipsByMethod.orange_money + tipsByMethod.mtn_momo,
    platformFeesByMethod: feesByMethod,
    platformFeesTotal: feesByMethod.cash + feesByMethod.orange_money + feesByMethod.mtn_momo,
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
