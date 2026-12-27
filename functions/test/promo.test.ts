import { effectivePrice } from '../src/domain/orders';

describe('Offres promotionnelles', () => {
  const p = { price: 50000, promoPrice: 40000, promoFrom: '2026-12-20', promoUntil: '2026-12-31' };
  it('applique la promo pendant la période', () => {
    expect(effectivePrice(p, '2026-12-25')).toBe(40000);
    expect(effectivePrice(p, '2026-12-20')).toBe(40000);
    expect(effectivePrice(p, '2026-12-31')).toBe(40000);
  });
  it('revient au prix normal avant et après', () => {
    expect(effectivePrice(p, '2026-12-19')).toBe(50000);
    expect(effectivePrice(p, '2027-01-01')).toBe(50000);
  });
  it('sans dates, la promo est permanente ; un prix promo trop élevé est ignoré', () => {
    expect(effectivePrice({ price: 50000, promoPrice: 45000 }, '2030-01-01')).toBe(45000);
    expect(effectivePrice({ price: 50000, promoPrice: 60000 }, '2030-01-01')).toBe(50000);
    expect(effectivePrice({ price: 50000, promoPrice: null }, '2030-01-01')).toBe(50000);
  });
});
