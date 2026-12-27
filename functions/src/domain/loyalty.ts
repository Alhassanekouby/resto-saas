/**
 * Fidélité : comptes clients, coupons de réduction et parrainage.
 *
 *  - Un compte client vaut pour UNE entreprise (tous ses établissements).
 *  - Coupon : pourcentage ou montant fixe ; public (code à partager) ou
 *    réservé à un client ; conditions : minimum de commande, plafond,
 *    période, nombre d'utilisations total et par client.
 *  - Parrainage : le filleul reçoit un coupon de bienvenue à l'inscription ;
 *    le parrain reçoit un coupon quand la 1re commande du filleul est payée.
 *
 * La réduction s'applique sur le total TTC ; la TVA est recalculée sur les
 * montants réduits, ligne par ligne, pour rester juste sur le ticket.
 */
import { PricedOrder, vatIncluded } from './orders';

export type CouponType = 'percent' | 'fixed';

export interface CouponDoc {
  id: string;
  code: string;
  label?: string | null;
  type: CouponType;
  /** Pourcentage (1 à 100) ou montant dans la devise. */
  value: number;
  minOrder?: number | null;
  /** Plafond de réduction pour un pourcentage. */
  maxDiscount?: number | null;
  validFrom?: string | null;
  validUntil?: string | null;
  usageLimit?: number | null;
  usedCount?: number;
  perCustomerLimit?: number | null;
  /** Réservé à ce client ; null : code public. */
  customerUid?: string | null;
  active: boolean;
  source?: string;
}

export interface RewardSetting {
  type: CouponType;
  value: number;
}

export interface LoyaltySettings {
  referralEnabled: boolean;
  refereeReward: RewardSetting;
  referrerReward: RewardSetting;
  /** Montant minimum de la 1re commande du filleul pour récompenser le parrain. */
  rewardMinOrder: number;
  /** Durée de validité des coupons de parrainage, en jours. */
  rewardValidityDays: number;
}

export const DEFAULT_LOYALTY: LoyaltySettings = {
  referralEnabled: false,
  refereeReward: { type: 'percent', value: 10 },
  referrerReward: { type: 'percent', value: 10 },
  rewardMinOrder: 0,
  rewardValidityDays: 60,
};

export function loyaltyFrom(data: Record<string, unknown> | undefined): LoyaltySettings {
  if (!data) return DEFAULT_LOYALTY;
  const reward = (v: unknown, fallback: RewardSetting): RewardSetting => {
    const r = v as Partial<RewardSetting> | undefined;
    return r && (r.type === 'percent' || r.type === 'fixed') && typeof r.value === 'number'
      ? { type: r.type, value: r.value } : fallback;
  };
  return {
    referralEnabled: data.referralEnabled === true,
    refereeReward: reward(data.refereeReward, DEFAULT_LOYALTY.refereeReward),
    referrerReward: reward(data.referrerReward, DEFAULT_LOYALTY.referrerReward),
    rewardMinOrder: typeof data.rewardMinOrder === 'number' ? data.rewardMinOrder : 0,
    rewardValidityDays: typeof data.rewardValidityDays === 'number' ? data.rewardValidityDays : 60,
  };
}

// ---------------------------------------------------------------------------
// Codes
// ---------------------------------------------------------------------------

/** Sans 0/O ni 1/I/L : lisibles à l'oral et sur un ticket. */
const ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

export function normalizeCode(code: string): string {
  return code.trim().toUpperCase().replace(/\s+/g, '');
}

export function randomCode(length: number, random: () => number = Math.random): string {
  let s = '';
  for (let i = 0; i < length; i++) s += ALPHABET[Math.floor(random() * ALPHABET.length)];
  return s;
}

// ---------------------------------------------------------------------------
// Coupons
// ---------------------------------------------------------------------------

export class CouponError extends Error {}

/** Montant de la réduction pour un total TTC donné (jamais plus que le total). */
export function computeDiscount(
  type: CouponType, value: number, subtotal: number, maxDiscount?: number | null,
): number {
  let d = type === 'percent' ? Math.floor((subtotal * value) / 100) : value;
  if (type === 'percent' && maxDiscount && maxDiscount > 0) d = Math.min(d, maxDiscount);
  return Math.max(0, Math.min(d, subtotal));
}

export interface CouponContext {
  uid: string;
  /** Jour d'activité de l'établissement (AAAA-MM-JJ). */
  today: string;
  subtotal: number;
  /** Nombre d'utilisations de ce coupon par ce client. */
  customerUses: number;
  currency: string;
}

/** Vérifie un coupon et renvoie la réduction, ou lève une CouponError lisible. */
export function evaluateCoupon(coupon: CouponDoc, ctx: CouponContext): number {
  if (!coupon.active) throw new CouponError('Ce code promo n\'est plus actif.');
  if (coupon.customerUid && coupon.customerUid !== ctx.uid) {
    throw new CouponError('Ce code promo est réservé à un autre client.');
  }
  if (coupon.validFrom && ctx.today < coupon.validFrom) {
    throw new CouponError('Ce code promo n\'est pas encore valable.');
  }
  if (coupon.validUntil && ctx.today > coupon.validUntil) {
    throw new CouponError('Ce code promo a expiré.');
  }
  if (coupon.usageLimit && (coupon.usedCount ?? 0) >= coupon.usageLimit) {
    throw new CouponError('Ce code promo a atteint son nombre maximal d\'utilisations.');
  }
  const perCustomer = coupon.perCustomerLimit ?? 1;
  if (perCustomer > 0 && ctx.customerUses >= perCustomer) {
    throw new CouponError('Vous avez déjà utilisé ce code promo.');
  }
  if (coupon.minOrder && ctx.subtotal < coupon.minOrder) {
    throw new CouponError(`Commande minimum pour ce code : ${coupon.minOrder} ${ctx.currency}.`);
  }
  const discount = computeDiscount(coupon.type, coupon.value, ctx.subtotal, coupon.maxDiscount);
  if (discount <= 0) throw new CouponError('Ce code promo ne donne aucune réduction sur cette commande.');
  return discount;
}

export interface DiscountedTotals {
  subtotal: number;
  discountAmount: number;
  total: number;
  vatTotal: number;
  vatBreakdown: { code: string; basisPoints: number; base: number; vat: number }[];
}

/**
 * Répartit la réduction sur les lignes au prorata (méthode du plus grand
 * reste, pour tomber juste à l'unité) puis recalcule la TVA par taux.
 */
export function applyDiscount(priced: PricedOrder, discount: number): DiscountedTotals {
  const subtotal = priced.total;
  const d = Math.max(0, Math.min(discount, subtotal));
  const shares = priced.lines.map((l) => (subtotal === 0 ? 0 : (l.lineTotal * d) / subtotal));
  const floors = shares.map(Math.floor);
  let rest = d - floors.reduce((a, b) => a + b, 0);
  const order = shares
    .map((s, i) => ({ i, frac: s - Math.floor(s) }))
    .sort((a, b) => b.frac - a.frac || a.i - b.i);
  for (const { i } of order) {
    if (rest <= 0) break;
    floors[i] += 1;
    rest -= 1;
  }

  const breakdown = new Map<string, { code: string; basisPoints: number; base: number; vat: number }>();
  priced.lines.forEach((line, i) => {
    const amount = line.lineTotal - floors[i];
    const vat = vatIncluded(amount, line.vatBasisPoints);
    const entry = breakdown.get(line.vatRateCode) ?? {
      code: line.vatRateCode, basisPoints: line.vatBasisPoints, base: 0, vat: 0,
    };
    entry.base += amount - vat;
    entry.vat += vat;
    breakdown.set(line.vatRateCode, entry);
  });
  const vatBreakdown = [...breakdown.values()];
  return {
    subtotal,
    discountAmount: d,
    total: subtotal - d,
    vatTotal: vatBreakdown.reduce((s, b) => s + b.vat, 0),
    vatBreakdown,
  };
}

/** Dernier jour de validité : aujourd'hui + n jours (AAAA-MM-JJ). */
export function addDays(day: string, days: number): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

/** Coupon de parrainage réservé à un client (bienvenue ou récompense). */
export function referralCoupon(params: {
  id: string;
  code: string;
  customerUid: string;
  reward: RewardSetting;
  today: string;
  validityDays: number;
  source: 'referral_welcome' | 'referral_reward';
}): CouponDoc & { validUntil: string } {
  return {
    id: params.id,
    code: params.code,
    label: params.source === 'referral_welcome' ? 'Bienvenue (parrainage)' : 'Merci pour votre parrainage',
    type: params.reward.type,
    value: params.reward.value,
    minOrder: null,
    maxDiscount: null,
    validFrom: params.today,
    validUntil: addDays(params.today, params.validityDays),
    usageLimit: 1,
    usedCount: 0,
    perCustomerLimit: 1,
    customerUid: params.customerUid,
    active: true,
    source: params.source,
  };
}

/** Le client est-il connecté avec un vrai compte (pas en anonyme) ? */
export function hasCustomerAccount(token: Record<string, unknown> | undefined): boolean {
  const provider = (token?.firebase as { sign_in_provider?: string } | undefined)?.sign_in_provider;
  return Boolean(provider) && provider !== 'anonymous';
}
