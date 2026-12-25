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
  vatTotal: number;
  vatBreakdown: { code: string; basisPoints: number; base: number; vat: number }[];
  lines: { name: string; quantity: number; unitPrice?: number; lineTotal?: number; options?: { name: string }[] }[];
}

export interface ReceiptPayment {
  id: string;
  method: string;
  amount: number;
  change?: number;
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
    total: order.total,
    payments: payments.map((p) => ({ method: p.method, amount: p.amount, change: p.change ?? 0 })),
    change: payments.reduce((s, p) => s + (p.change ?? 0), 0),
  };
}
