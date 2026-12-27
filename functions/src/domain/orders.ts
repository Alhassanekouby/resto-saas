/**
 * Calcul d'une commande à partir du catalogue (cahier des charges, § 6.4).
 *
 * Le serveur ne fait JAMAIS confiance aux prix envoyés par l'application :
 * il relit chaque produit, vérifie les options et recalcule tout.
 * Les prix du catalogue sont TTC ; la TVA est extraite du TTC.
 * Tous les montants sont des entiers dans l'unité de la devise (GNF, XOF).
 */

export interface OptionChoiceDoc {
  name: string;
  price: number;
  available?: boolean;
}

export interface OptionGroupDoc {
  name: string;
  min: number;
  max: number;
  options: OptionChoiceDoc[];
}

export interface ProductDoc {
  id: string;
  name: string;
  price: number;
  promoPrice?: number | null;
  /** Offre promotionnelle : premier et dernier jour (AAAA-MM-JJ), facultatifs. */
  promoFrom?: string | null;
  promoUntil?: string | null;
  vatRateCode: string;
  available: boolean;
  status: string;
  maxQuantity?: number | null;
  station?: string | null;
  allergens?: string[];
  optionGroups?: OptionGroupDoc[];
}

export interface VatRate {
  code: string;
  label?: string;
  basisPoints: number;
}

export interface OrderItemInput {
  productId: string;
  quantity: number;
  selections: { group: string; choices: string[] }[];
  note?: string;
}

export interface OrderLine {
  productId: string;
  name: string;
  quantity: number;
  basePrice: number;
  options: { group: string; name: string; price: number }[];
  unitPrice: number;
  lineTotal: number;
  vatRateCode: string;
  vatBasisPoints: number;
  vatAmount: number;
  station: string | null;
  allergens: string[];
  note: string | null;
}

export interface PricedOrder {
  lines: OrderLine[];
  itemCount: number;
  total: number;
  vatTotal: number;
  vatBreakdown: { code: string; basisPoints: number; base: number; vat: number }[];
}

export class OrderError extends Error {}

export const DEFAULT_MAX_QUANTITY = 50;

/** TVA comprise dans un montant TTC, arrondie à l'unité la plus proche. */
export function vatIncluded(amountTtc: number, basisPoints: number): number {
  if (basisPoints <= 0) return 0;
  return Math.round((amountTtc * basisPoints) / (10000 + basisPoints));
}

/**
 * Prix unitaire appliqué : le prix promotionnel s'il est valable ce jour-là
 * (jour d'activité de l'établissement), sinon le prix normal.
 */
export function effectivePrice(product: Pick<ProductDoc, 'price' | 'promoPrice' | 'promoFrom' | 'promoUntil'>, today: string): number {
  const promo = product.promoPrice;
  if (promo === null || promo === undefined || promo < 0 || promo >= product.price) return product.price;
  if (product.promoFrom && today < product.promoFrom) return product.price;
  if (product.promoUntil && today > product.promoUntil) return product.price;
  return promo;
}

export function priceOrder(
  items: OrderItemInput[],
  products: Map<string, ProductDoc>,
  vatRates: VatRate[],
  today = '0000-00-00',
): PricedOrder {
  if (items.length === 0) {
    throw new OrderError('La commande est vide.');
  }

  const lines: OrderLine[] = items.map((item) => {
    const product = products.get(item.productId);
    if (!product) {
      throw new OrderError('Un produit de votre panier n\'existe plus.');
    }
    if (product.status !== 'active' || !product.available) {
      throw new OrderError(`« ${product.name} » n'est plus disponible.`);
    }
    const maxQty = product.maxQuantity ?? DEFAULT_MAX_QUANTITY;
    if (!Number.isInteger(item.quantity) || item.quantity < 1 || item.quantity > maxQty) {
      throw new OrderError(`Quantité invalide pour « ${product.name} » (maximum ${maxQty}).`);
    }

    const options = resolveOptions(product, item.selections);
    const basePrice = effectivePrice(product, today);
    const unitPrice = basePrice + options.reduce((sum, o) => sum + o.price, 0);
    const lineTotal = unitPrice * item.quantity;

    const rate = vatRates.find((r) => r.code === product.vatRateCode);
    if (!rate) {
      throw new OrderError(`Taux de TVA inconnu pour « ${product.name} ».`);
    }

    return {
      productId: product.id,
      name: product.name,
      quantity: item.quantity,
      basePrice,
      options,
      unitPrice,
      lineTotal,
      vatRateCode: rate.code,
      vatBasisPoints: rate.basisPoints,
      vatAmount: vatIncluded(lineTotal, rate.basisPoints),
      station: product.station ?? null,
      allergens: product.allergens ?? [],
      note: item.note?.trim() ? item.note.trim() : null,
    };
  });

  const breakdown = new Map<string, { code: string; basisPoints: number; base: number; vat: number }>();
  for (const line of lines) {
    const entry = breakdown.get(line.vatRateCode) ?? {
      code: line.vatRateCode, basisPoints: line.vatBasisPoints, base: 0, vat: 0,
    };
    entry.base += line.lineTotal - line.vatAmount;
    entry.vat += line.vatAmount;
    breakdown.set(line.vatRateCode, entry);
  }

  return {
    lines,
    itemCount: lines.reduce((n, l) => n + l.quantity, 0),
    total: lines.reduce((sum, l) => sum + l.lineTotal, 0),
    vatTotal: lines.reduce((sum, l) => sum + l.vatAmount, 0),
    vatBreakdown: [...breakdown.values()],
  };
}

/** Vérifie les choix d'options du client contre la définition du produit. */
function resolveOptions(
  product: ProductDoc,
  selections: { group: string; choices: string[] }[],
): { group: string; name: string; price: number }[] {
  const groups = product.optionGroups ?? [];
  const resolved: { group: string; name: string; price: number }[] = [];

  for (const s of selections) {
    if (!groups.some((g) => g.name === s.group)) {
      throw new OrderError(`Option « ${s.group} » inconnue pour « ${product.name} ».`);
    }
  }

  for (const group of groups) {
    const chosen = selections.find((s) => s.group === group.name)?.choices ?? [];
    if (new Set(chosen).size !== chosen.length) {
      throw new OrderError(`Choix en double dans « ${group.name} ».`);
    }
    if (chosen.length < group.min || chosen.length > group.max) {
      throw new OrderError(
        group.min === group.max
          ? `« ${product.name} » : choisissez ${group.min} option(s) dans « ${group.name} ».`
          : `« ${product.name} » : choisissez entre ${group.min} et ${group.max} option(s) dans « ${group.name} ».`,
      );
    }
    for (const name of chosen) {
      const choice = group.options.find((o) => o.name === name);
      if (!choice || choice.available === false) {
        throw new OrderError(`Le choix « ${name} » n'est pas disponible.`);
      }
      resolved.push({ group: group.name, name: choice.name, price: choice.price });
    }
  }
  return resolved;
}

/** Date du jour (AAAA-MM-JJ) dans le fuseau de l'établissement. */
export function businessDate(now: Date, timeZone: string): string {
  // On assemble AAAA-MM-JJ nous-mêmes : le format « en-CA » varie selon la
  // version de Node (certaines donnent 12/24/2026, ce qui casse les chemins).
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit',
  }).formatToParts(now);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '';
  return `${get('year')}-${get('month')}-${get('day')}`;
}
