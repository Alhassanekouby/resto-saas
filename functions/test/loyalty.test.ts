import {
  computeDiscount, evaluateCoupon, applyDiscount, referralCoupon, addDays, normalizeCode, randomCode,
  hasCustomerAccount, loyaltyFrom, CouponDoc, CouponError,
} from '../src/domain/loyalty';
import { orderEffects } from '../src/domain/orderEvents';
import { priceOrder, ProductDoc } from '../src/domain/orders';

const base: CouponDoc = { id: 'c1', code: 'RAMADAN10', type: 'percent', value: 10, active: true, usedCount: 0 };
const ctx = { uid: 'u1', today: '2026-12-27', subtotal: 20000, customerUses: 0, currency: 'GNF' };

describe('Coupons', () => {
  it('calcule pourcentage, plafond et montant fixe', () => {
    expect(computeDiscount('percent', 10, 20500)).toBe(2050);
    expect(computeDiscount('percent', 50, 20000, 3000)).toBe(3000);
    expect(computeDiscount('fixed', 2000, 20000)).toBe(2000);
    expect(computeDiscount('fixed', 50000, 20000)).toBe(20000); // jamais plus que le total
  });

  it('accepte un coupon valable', () => {
    expect(evaluateCoupon(base, ctx)).toBe(2000);
  });

  it('refuse avec un message clair', () => {
    const cases: [Partial<CouponDoc>, Partial<typeof ctx>, RegExp][] = [
      [{ active: false }, {}, /plus actif/],
      [{ customerUid: 'u2' }, {}, /réservé à un autre client/],
      [{ validFrom: '2027-01-01' }, {}, /pas encore valable/],
      [{ validUntil: '2026-12-26' }, {}, /expiré/],
      [{ usageLimit: 5, usedCount: 5 }, {}, /nombre maximal/],
      [{}, { customerUses: 1 }, /déjà utilisé/],
      [{ minOrder: 25000 }, {}, /Commande minimum pour ce code : 25000 GNF/],
    ];
    for (const [c, x, msg] of cases) {
      expect(() => evaluateCoupon({ ...base, ...c }, { ...ctx, ...x })).toThrow(msg);
    }
  });

  it('utilisations illimitées par client avec perCustomerLimit = 0', () => {
    expect(evaluateCoupon({ ...base, perCustomerLimit: 0 }, { ...ctx, customerUses: 9 })).toBe(2000);
    expect(() => evaluateCoupon({ ...base, perCustomerLimit: 2 }, { ...ctx, customerUses: 2 })).toThrow(CouponError);
  });

  it('répartit la réduction et recalcule la TVA par taux', () => {
    const products = new Map<string, ProductDoc>([
      ['a', { id: 'a', name: 'Riz', price: 10000, vatRateCode: 'N', available: true, status: 'active' }],
      ['b', { id: 'b', name: 'Jus', price: 5000, vatRateCode: 'Z', available: true, status: 'active' }],
    ]);
    const priced = priceOrder([
      { productId: 'a', quantity: 1, selections: [] },
      { productId: 'b', quantity: 1, selections: [] },
    ], products, [{ code: 'N', basisPoints: 1800 }, { code: 'Z', basisPoints: 0 }]);
    const t = applyDiscount(priced, 3001);
    expect(t).toMatchObject({ subtotal: 15000, discountAmount: 3001, total: 11999 });
    const sum = t.vatBreakdown.reduce((s, b) => s + b.base + b.vat, 0);
    expect(sum).toBe(11999);
    expect(t.vatBreakdown.find((b) => b.code === 'Z')!.vat).toBe(0);
    expect(t.vatTotal).toBe(t.vatBreakdown.find((b) => b.code === 'N')!.vat);
  });
});

describe('Parrainage et comptes', () => {
  it('coupon de parrainage réservé, à usage unique, avec date de fin', () => {
    const c = referralCoupon({ id: 'x', code: 'P-ABC', customerUid: 'u1', reward: { type: 'fixed', value: 1500 },
      today: '2026-12-27', validityDays: 60, source: 'referral_reward' });
    expect(c).toMatchObject({ customerUid: 'u1', usageLimit: 1, perCustomerLimit: 1, validUntil: '2027-02-25', value: 1500 });
    expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
  });

  it('codes lisibles et normalisés', () => {
    expect(normalizeCode(' ramadan 10 ')).toBe('RAMADAN10');
    expect(randomCode(6)).toMatch(/^[A-HJ-KM-NP-Z2-9]{6}$/);
  });

  it('reconnaît un vrai compte client', () => {
    expect(hasCustomerAccount({ firebase: { sign_in_provider: 'anonymous' } })).toBe(false);
    expect(hasCustomerAccount({ firebase: { sign_in_provider: 'password' } })).toBe(true);
    expect(hasCustomerAccount({ firebase: { sign_in_provider: 'phone' } })).toBe(true);
    expect(hasCustomerAccount(undefined)).toBe(false);
  });

  it('réglages par défaut : parrainage désactivé', () => {
    expect(loyaltyFrom(undefined).referralEnabled).toBe(false);
    expect(loyaltyFrom({ referralEnabled: true, referrerReward: { type: 'fixed', value: 1000 } }).referrerReward)
      .toEqual({ type: 'fixed', value: 1000 });
  });

  it('effets d\'une commande sur la fidélité', () => {
    const withCoupon = { discount: { couponId: 'c1' }, customerUid: 'u1' };
    expect(orderEffects({ status: 'new', ...withCoupon }, { status: 'cancelled', ...withCoupon }))
      .toEqual({ releaseCoupon: true, countForCustomer: false });
    expect(orderEffects({ status: 'new', ...withCoupon }, { status: 'cancelled', couponReleased: true, ...withCoupon }).releaseCoupon)
      .toBe(false);
    expect(orderEffects({ paymentStatus: 'partial', customerUid: 'u1' }, { paymentStatus: 'paid', customerUid: 'u1' }))
      .toEqual({ releaseCoupon: false, countForCustomer: true });
    expect(orderEffects({ paymentStatus: 'partial', customerUid: null }, { paymentStatus: 'paid', customerUid: null }).countForCustomer)
      .toBe(false);
    expect(orderEffects({ paymentStatus: 'paid', customerUid: 'u1' }, { paymentStatus: 'paid', customerUid: 'u1' }).countForCustomer)
      .toBe(false);
  });
});
