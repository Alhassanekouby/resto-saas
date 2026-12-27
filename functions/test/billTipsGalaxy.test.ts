import { changeDue, assertTip, tipSuggestions, closeSessionReport } from '../src/domain/payments';
import { paymentDelta } from '../src/domain/stats';
import { buildReceipt } from '../src/domain/receipt';
import { buildBill, tipSettings } from '../src/domain/bill';
import { buildEntry, cityKey, entryId } from '../src/domain/marketplace';

describe('Pourboire', () => {
  it('monnaie rendue après addition et pourboire', () => {
    expect(changeDue(18000, 20000, 1000)).toBe(1000);
    expect(() => changeDue(18000, 18500, 1000)).toThrow(/inférieur/);
  });

  it('pourboire plafonné au montant de l\'addition', () => {
    expect(() => assertTip(2000, 18000)).not.toThrow();
    expect(() => assertTip(20000, 18000)).toThrow(/trop élevé/);
    expect(() => assertTip(-5, 18000)).toThrow(/invalide/);
  });

  it('suggestions arrondies à l\'unité', () => {
    expect(tipSuggestions(18500, [5, 10, 15])).toEqual([
      { percent: 5, tip: 925, total: 19425 },
      { percent: 10, tip: 1850, total: 20350 },
      { percent: 15, tip: 2775, total: 21275 },
    ]);
  });

  it('hors chiffre d\'affaires, suivi à part', () => {
    expect(paymentDelta('cash', 18000, 1000)).toEqual({
      revenue: 18000, paymentsCount: 1, byMethod: { cash: 18000 }, tipsTotal: 1000, tipsByMethod: { cash: 1000 },
    });
    expect(paymentDelta('cash', 18000)).not.toHaveProperty('tipsTotal');
  });

  it('les pourboires en espèces sont attendus dans le tiroir', () => {
    const r = closeSessionReport(10000, [
      { method: 'cash', kind: 'payment', amount: 18000, tip: 1000 },
      { method: 'orange_money', kind: 'payment', amount: 5000, tip: 500 },
    ], 29000);
    expect(r).toMatchObject({ expectedCash: 29000, difference: 0, tipsTotal: 1500,
      tipsByMethod: { cash: 1000, orange_money: 500, mtn_momo: 0 } });
  });

  it('le ticket montre le pourboire hors total TTC', () => {
    const receipt = buildReceipt(
      { legalName: 'SARL', taxIdLabel: 'NIF', taxId: '1', rccm: 'R' },
      { name: 'Chez Mariam' },
      { id: 'o1', displayNumber: '001', orderType: 'dine_in', tableLabel: 'T1', currency: 'GNF',
        total: 18000, vatTotal: 2746, vatBreakdown: [], lines: [] },
      [{ id: 'p1', method: 'cash', amount: 18000, tip: 1000, change: 1000 }],
      '2026-000001', '2026-12-27T10:00:00Z',
    );
    expect(receipt).toMatchObject({ total: 18000, tipTotal: 1000, totalPaid: 19000 });
  });
});

describe('Addition', () => {
  const order = {
    id: 'o1', displayNumber: '007', orderType: 'dine_in', tableLabel: 'T4', currency: 'GNF',
    total: 18000, subtotal: 20000, discount: { code: 'TEST10', amount: 2000 }, vatTotal: 2746,
    vatBreakdown: [], paidAmount: 5000, refundedAmount: 0,
    lines: [{ name: 'Riz gras', quantity: 2, unitPrice: 10000, lineTotal: 20000, options: [{ name: 'Sauce feuille' }] }],
  };

  it('reste à payer, réduction et suggestions de pourboire', () => {
    const bill = buildBill({ order, restaurant: { name: 'Chez Mariam' }, company: { commercialName: 'Mariam' },
      issuedAtIso: 'x', billNumber: 1 });
    expect(bill).toMatchObject({ kind: 'bill', total: 18000, subtotal: 20000, paid: 5000, remaining: 13000,
      discount: { code: 'TEST10', amount: 2000 }, tipsEnabled: true });
    expect(bill.tipSuggestions.map((s) => s.percent)).toEqual([5, 10, 15]);
    expect(bill.lines[0].options).toEqual(['Sauce feuille']);
  });

  it('pourboires désactivés ou personnalisés par l\'établissement', () => {
    expect(tipSettings({ tipsEnabled: false }).enabled).toBe(false);
    expect(tipSettings({ tipPercents: [10, 20, 99] }).percents).toEqual([10, 20]);
    const bill = buildBill({ order: { ...order, paidAmount: 18000 }, restaurant: {}, company: {}, issuedAtIso: 'x', billNumber: 2 });
    expect(bill.tipSuggestions).toEqual([]); // déjà soldée
  });
});

describe('Galaxie partenaire', () => {
  const company = { commercialName: 'Mariam', status: 'active', country: 'GN' };
  const restaurant = { name: 'Kaloum', status: 'active', city: '  Conakry ', address: 'Rue KA-020',
    phone: '+224 620 00 00 00', gps: { lat: 9.5, lng: -13.7 }, currency: 'GNF' };

  it('fiche publique d\'un établissement ouvert', () => {
    expect(buildEntry('c1', 'r1', company, restaurant)).toMatchObject({
      name: 'Kaloum', companyName: 'Mariam', city: 'Conakry', cityKey: 'conakry', listed: true,
      gps: { lat: 9.5, lng: -13.7 }, currency: 'GNF',
    });
    expect(entryId('c1', 'r1')).toBe('c1_r1');
    expect(cityKey('Thiès')).toBe('thies');
  });

  it('masquée si l\'entreprise est retirée, suspendue, ou l\'établissement fermé', () => {
    expect(buildEntry('c', 'r', { ...company, marketplaceListed: false }, restaurant)!.listed).toBe(false);
    expect(buildEntry('c', 'r', { ...company, status: 'suspended' }, restaurant)!.listed).toBe(false);
    expect(buildEntry('c', 'r', company, { ...restaurant, status: 'suspended' })!.listed).toBe(false);
    expect(buildEntry('c', 'r', { ...company, status: 'deleted' }, restaurant)).toBeNull();
    expect(buildEntry('c', 'r', company, undefined)).toBeNull();
  });

  it('coordonnées GPS invalides ignorées', () => {
    expect(buildEntry('c', 'r', company, { ...restaurant, gps: { lat: 200, lng: 0 } })!.gps).toBeNull();
  });
});
