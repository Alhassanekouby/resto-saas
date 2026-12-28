/**
 * R1 — Statistiques du jour, tenues à jour par les Cloud Functions au fil
 * des événements (commande, paiement, remboursement, annulation).
 * Chaque fonction renvoie un « delta » : les nombres sont ajoutés au
 * document du jour (incréments atomiques), les textes sont simplement posés.
 */

export type Delta = { [key: string]: number | string | Delta };

export function orderCreatedDelta(channel: string, orderType: string): Delta {
  return { ordersCount: 1, byChannel: { [channel]: 1 }, byOrderType: { [orderType]: 1 } };
}

export function paymentDelta(method: string, amount: number, tip = 0, fee = 0): Delta {
  const delta: Delta = { revenue: amount, paymentsCount: 1, byMethod: { [method]: amount } };
  // Commission de la plateforme : due à l'éditeur, jamais dans le CA.
  if (fee > 0) {
    delta.platformFeesTotal = fee;
    delta.platformFeesByMethod = { [method]: fee };
  }
  // Pourboires : suivis à part, hors chiffre d'affaires.
  if (tip > 0) {
    delta.tipsTotal = tip;
    delta.tipsByMethod = { [method]: tip };
  }
  return delta;
}

export function refundDelta(method: string, amount: number): Delta {
  return { revenue: -amount, refundsTotal: amount, refundsCount: 1, byMethod: { [method]: -amount } };
}

export function cancelDelta(): Delta {
  return { cancelledCount: 1 };
}

export interface PaidLine {
  productId: string;
  name: string;
  quantity: number;
  lineTotal: number;
}

/** Commande soldée : panier moyen, TVA collectée et ventes par produit. */
export function paidOrderDelta(total: number, vatTotal: number, lines: PaidLine[]): Delta {
  const products: Delta = {};
  for (const l of lines) {
    const prev = (products[l.productId] as Delta | undefined) ?? { name: l.name, quantity: 0, amount: 0 };
    products[l.productId] = {
      name: l.name,
      quantity: (prev.quantity as number) + l.quantity,
      amount: (prev.amount as number) + l.lineTotal,
    };
  }
  return { paidOrders: 1, paidOrdersTotal: total, vatCollected: vatTotal, products };
}

/** Fusionne plusieurs deltas (les nombres s'additionnent). */
export function mergeDeltas(...deltas: Delta[]): Delta {
  const out: Delta = {};
  for (const d of deltas) {
    for (const [k, v] of Object.entries(d)) {
      const cur = out[k];
      if (typeof v === 'number') out[k] = (typeof cur === 'number' ? cur : 0) + v;
      else if (typeof v === 'string') out[k] = v;
      else out[k] = mergeDeltas(typeof cur === 'object' ? cur : {}, v);
    }
  }
  return out;
}
