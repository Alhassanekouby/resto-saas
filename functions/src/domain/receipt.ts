/**
 * $2 — Ticket de caisse conforme (Guinée puis Sénégal).
 * Mentions : raison sociale, NIF / NINEA, RCCM, adresse, numéro de ticket
 * séquentiel sans trou, date, détail des articles, TVA par taux, total TTC,
 * moyens de paiement et monnaie rendue.
 * Le ticket est figé au moment de son émission : il n'est jamais modifié.
 */

export interface ReceiptCompany {
  legalName: string;
  commercialName?: string;
  taxIdLabel: string;
  taxId: string;
  rccm: string;
  /** « RCCM » dans l'espace OHADA, autre registre ailleurs. */
  registryLabel?: string;
  headOfficeAddress?: string;
}

export interface ReceiptRestaurant {
  name: string;
  address?: string;
  phone?: string;
}

export interface ReceiptOrder {
  id: string;
  displayNumber: string;
  orderType: string;
  tableLabel: string | null;
  currency: string;
  total: number;
  /** Total avant réduction (code promo), s'il y en a une. */
  subtotal?: number;
  /** Frais de service de la plateforme (hors TVA, pour le compte de l'éditeur). */
  platformFee?: number;
  discount?: { code: string; label?: string | null; amount: number } | null;
  vatTotal: number;
  vatBreakdown: { code: string; basisPoints: number; base: number; vat: number }[];
  lines: { name: string; quantity: number; unitPrice?: number; lineTotal?: number; options?: { name: string }[] }[];
}

export interface ReceiptPayment {
  id: string;
  method: string;
  amount: number;
  change?: number;
  /** Pourboire versé avec ce paiement, hors total TTC. */
  tip?: number;
  /** Part de frais de service plateforme perçue avec ce paiement. */
  fee?: number;
}

/** Numéro de ticket : préfixe de l'établissement, année et séquence sur 6 chiffres. */
export function receiptNumber(year: string, sequence: number): string {
  return `${year}-${String(sequence).padStart(6, '0')}`;
}

export function buildReceipt(
  company: ReceiptCompany,
  restaurant: ReceiptRestaurant,
  order: ReceiptOrder,
  payments: ReceiptPayment[],
  number: string,
  issuedAtIso: string,
) {
  const paid = payments.reduce((s, p) => s + p.amount, 0);
  if (paid < order.total) {
    throw new Error('Un ticket ne peut être émis que pour une commande entièrement payée.');
  }
  return {
    number,
    issuedAt: issuedAtIso,
    seller: {
      legalName: company.legalName,
      commercialName: company.commercialName ?? null,
      taxIdLabel: company.taxIdLabel,
      taxId: company.taxId,
      rccm: company.rccm,
      registryLabel: company.registryLabel ?? 'RCCM',
      address: restaurant.address ?? company.headOfficeAddress ?? null,
      establishment: restaurant.name,
      phone: restaurant.phone ?? null,
    },
    orderId: order.id,
    orderNumber: order.displayNumber,
    orderType: order.orderType,
    tableLabel: order.tableLabel,
    currency: order.currency,
    lines: order.lines.map((l) => ({
      name: l.name,
      quantity: l.quantity,
      unitPrice: l.unitPrice ?? null,
      lineTotal: l.lineTotal ?? null,
      options: (l.options ?? []).map((o) => o.name),
    })),
    vatBreakdown: order.vatBreakdown,
    vatTotal: order.vatTotal,
    subtotal: order.subtotal ?? order.total,
    discount: order.discount
      ? { code: order.discount.code, label: order.discount.label ?? null, amount: order.discount.amount }
      : null,
    total: order.total,
    payments: payments.map((p) => ({
      method: p.method, amount: p.amount, change: p.change ?? 0, tip: p.tip ?? 0, fee: p.fee ?? 0,
    })),
    // Frais de service plateforme : hors total TTC et hors TVA, perçus pour
    // le compte de l'éditeur de la plateforme.
    platformFee: payments.reduce((s, p) => s + (p.fee ?? 0), 0),
    change: payments.reduce((s, p) => s + (p.change ?? 0), 0),
    // Le pourboire ne fait pas partie du total TTC ni de la TVA.
    tipTotal: payments.reduce((s, p) => s + (p.tip ?? 0), 0),
    totalPaid: order.total + payments.reduce((s, p) => s + (p.tip ?? 0) + (p.fee ?? 0), 0),
  };
}
