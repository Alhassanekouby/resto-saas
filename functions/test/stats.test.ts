import { orderCreatedDelta, paymentDelta, refundDelta, paidOrderDelta, mergeDeltas, cancelDelta } from '../src/domain/stats';

describe('R1 — statistiques du jour', () => {
  it('compte les commandes par canal et par type', () => {
    expect(orderCreatedDelta('qr', 'dine_in')).toEqual({ ordersCount: 1, byChannel: { qr: 1 }, byOrderType: { dine_in: 1 } });
  });
  it('un remboursement diminue le chiffre d\'affaires du moyen de paiement', () => {
    const d = mergeDeltas(paymentDelta('orange_money', 50000), refundDelta('orange_money', 10000));
    expect(d).toMatchObject({ revenue: 40000, refundsTotal: 10000, byMethod: { orange_money: 40000 } });
  });
  it('regroupe les ventes par produit', () => {
    const d = paidOrderDelta(132000, 20136, [
      { productId: 'thiep', name: 'Thiep', quantity: 2, lineTotal: 88000 },
      { productId: 'thiep', name: 'Thiep', quantity: 1, lineTotal: 44000 },
    ]);
    expect(d).toEqual({
      paidOrders: 1, paidOrdersTotal: 132000, vatCollected: 20136,
      products: { thiep: { name: 'Thiep', quantity: 3, amount: 132000 } },
    });
  });
  it('compte les annulations', () => {
    expect(mergeDeltas(cancelDelta(), cancelDelta())).toEqual({ cancelledCount: 2 });
  });
});
