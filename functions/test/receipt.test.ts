import { buildReceipt, receiptNumber } from '../src/domain/receipt';

const company = {
  legalName: 'JAMLA SARL', taxIdLabel: 'NIF', taxId: '123456789', rccm: 'GN.TCC.2026.B.00001',
  headOfficeAddress: 'Kaloum, Conakry',
};
const order = {
  id: 'o1', displayNumber: '002', orderType: 'dine_in', tableLabel: '5', currency: 'GNF',
  total: 80000, vatTotal: 12203,
  vatBreakdown: [{ code: 'standard', basisPoints: 1800, base: 67797, vat: 12203 }],
  lines: [{ name: 'Poulet braisé', quantity: 2, unitPrice: 40000, lineTotal: 80000, options: [{ name: 'Frites' }] }],
};

describe('$2 — ticket conforme', () => {
  it('numérote sans trou sur 6 chiffres', () => {
    expect(receiptNumber('2026', 42)).toBe('2026-000042');
  });
  it('porte les mentions légales et le détail de la TVA', () => {
    const r = buildReceipt(company, { name: 'JAMLA Kaloum' }, order,
      [{ id: 'p1', method: 'cash', amount: 30000, change: 0 }, { id: 'p2', method: 'orange_money', amount: 50000 }],
      '2026-000001', '2026-12-24T12:00:00.000Z');
    expect(r.seller).toMatchObject({ taxIdLabel: 'NIF', taxId: '123456789', rccm: 'GN.TCC.2026.B.00001', address: 'Kaloum, Conakry' });
    expect(r.vatTotal).toBe(12203);
    expect(r.payments).toHaveLength(2);
    expect(r.lines[0].options).toEqual(['Frites']);
  });
  it('refuse un ticket pour une commande non soldée', () => {
    expect(() => buildReceipt(company, { name: 'X' }, order, [{ id: 'p1', method: 'cash', amount: 1000 }], 'n', 'd'))
      .toThrow(/entièrement payée/);
  });
});
