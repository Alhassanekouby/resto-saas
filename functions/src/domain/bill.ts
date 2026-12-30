/**
 * Addition : relevé présenté au client AVANT le paiement (ce n'est pas le
 * ticket de caisse, qui n'est émis qu'une fois la commande soldée).
 * Elle reprend le détail, la réduction éventuelle, la TVA, ce qui est déjà
 * payé, le reste à payer et, si l'établissement le souhaite, des
 * suggestions de pourboire (facultatif, hors TVA).
 */
import { tipSuggestions } from './payments';

export const DEFAULT_TIP_PERCENTS = [5, 10, 15];

export interface BillInput {
  order: Record<string, unknown>;
  restaurant: Record<string, unknown>;
  company: Record<string, unknown>;
  issuedAtIso: string;
  billNumber: number;
}

const num = (v: unknown) => (typeof v === 'number' && Number.isFinite(v) ? v : 0);

export function tipSettings(restaurant: Record<string, unknown>): { enabled: boolean; percents: number[] } {
  const percents = Array.isArray(restaurant.tipPercents)
    ? (restaurant.tipPercents as unknown[]).filter((p): p is number => typeof p === 'number' && p > 0 && p <= 50).slice(0, 4)
    : DEFAULT_TIP_PERCENTS;
  return { enabled: restaurant.tipsEnabled !== false, percents: percents.length ? percents : DEFAULT_TIP_PERCENTS };
}

export function buildBill(input: BillInput) {
  const o = input.order;
  const total = num(o.total);
  const paid = num(o.paidAmount) - num(o.refundedAmount);
  const remaining = Math.max(0, total - paid);
  // Frais de service plateforme : en plus, hors TVA, dus à l'éditeur.
  const platformFee = num(o.platformFee);
  const platformFeePaid = num(o.platformFeePaid);
  const platformFeeDue = Math.max(0, platformFee - platformFeePaid);
  const tips = tipSettings(input.restaurant);
  const discount = o.discount as { code?: string; label?: string | null; amount?: number } | null | undefined;
  return {
    kind: 'bill',
    billNumber: input.billNumber,
    issuedAt: input.issuedAtIso,
    seller: {
      commercialName: input.company.commercialName ?? input.company.legalName ?? null,
      establishment: input.restaurant.name ?? null,
      address: input.restaurant.address ?? null,
      phone: input.restaurant.phone ?? null,
    },
    orderId: o.id,
    orderNumber: o.displayNumber,
    orderType: o.orderType,
    tableLabel: o.tableLabel ?? null,
    customerName: o.customerName ?? null,
    currency: o.currency,
    lines: ((o.lines ?? []) as Record<string, unknown>[]).map((l) => ({
      name: l.name,
      quantity: l.quantity,
      unitPrice: l.unitPrice ?? null,
      lineTotal: l.lineTotal ?? null,
      options: ((l.options ?? []) as { name: string }[]).map((x) => x.name),
    })),
    subtotal: num(o.subtotal) || total,
    discount: discount ? { code: discount.code ?? '', label: discount.label ?? null, amount: num(discount.amount) } : null,
    vatBreakdown: o.vatBreakdown ?? [],
    vatTotal: num(o.vatTotal),
    total,
    paid,
    remaining,
    platformFee,
    platformFeeDue,
    /** Total de l'addition, frais de service de la plateforme inclus. */
    grandTotal: total + platformFee,
    /** Déjà payé, frais de service inclus. */
    paidWithFees: paid + platformFeePaid,
    /** À payer maintenant : reste de l'addition + frais de service. */
    totalToPay: remaining + platformFeeDue,
    tipsEnabled: tips.enabled,
    // Pourboire calculé sur le repas ; le total proposé inclut les frais de service.
    tipSuggestions: tips.enabled && remaining > 0
      ? tipSuggestions(remaining, tips.percents).map((t) => ({ ...t, total: t.total + platformFeeDue }))
      : [],
  };
}
