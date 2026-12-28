import { remittanceTracking, remittanceLateness, daysBetween, TrackingRemittance, TrackingEntry } from '../src/domain/commission';

const base = (o: Partial<TrackingRemittance>): TrackingRemittance => ({
  id: 'remABC123', companyId: 'c1', companyName: 'Hasso', currency: 'GNF', amount: 6000, status: 'requested',
  periodFrom: '2026-12-20', periodTo: '2026-12-27', requestedDate: '2026-12-28', dueDate: '2027-01-04', ...o,
});

describe('suivi des versements', () => {
  test('jours entre deux dates', () => {
    expect(daysBetween('2026-12-28', '2027-01-04')).toBe(7);
  });

  test('retard : échéance dépassée sans paiement, ou paiement tardif', () => {
    expect(remittanceLateness(base({}), '2027-01-03')).toBe(0);
    expect(remittanceLateness(base({}), '2027-01-09')).toBe(5);
    expect(remittanceLateness(base({ status: 'paid', paidDate: '2027-01-06' }), '2027-02-01')).toBe(2);
    expect(remittanceLateness(base({ status: 'cancelled' }), '2027-02-01')).toBe(0);
  });

  test('une ligne par établissement avec ses numéros de commande et la référence de paiement', () => {
    const entries: TrackingEntry[] = [
      { remittanceId: 'remABC123', restaurantId: 'r2', restaurantName: 'Kaloum', orderNumber: 7, amount: 2000 },
      { remittanceId: 'remABC123', restaurantId: 'r1', restaurantName: 'Almamya', orderNumber: 3, amount: 2000 },
      { remittanceId: 'remABC123', restaurantId: 'r1', restaurantName: 'Almamya', orderNumber: 1, amount: 2000 },
    ];
    const { rows, companies } = remittanceTracking(
      [base({ status: 'paid', paidDate: '2027-01-02', paidReference: 'OM-889', paidMethod: 'Orange Money' })],
      entries, '2027-01-10');
    expect(rows.map((r) => [r.restaurantName, r.amount, r.orders.join(', '), r.paymentReference])).toEqual([
      ['Almamya', 4000, '001, 003', 'OM-889'],
      ['Kaloum', 2000, '007', 'OM-889'],
    ]);
    expect(rows[0].reference).toBe('ABC123');
    expect(companies[0]).toMatchObject({ paidAmount: 6000, pendingAmount: 0, lateAmount: 0, lastPaidDate: '2027-01-02' });
  });

  test('filtre des retards et synthèse', () => {
    const rems = [
      base({ id: 'a1' }),
      base({ id: 'a2', dueDate: '2027-01-20' }),
      base({ id: 'a3', status: 'declared', declaredReference: 'VIR-1' }),
      base({ id: 'a4', status: 'cancelled' }),
    ];
    const { rows, companies } = remittanceTracking(rems, [], '2027-01-10', 'late');
    expect(rows.map((r) => r.remittanceId).sort()).toEqual(['a1', 'a3']);
    expect(rows.find((r) => r.remittanceId === 'a3')?.paymentReference).toBe('VIR-1');
    expect(companies[0]).toMatchObject({ requests: 3, pendingAmount: 18000, lateAmount: 12000, lateCount: 2, maxDaysLate: 6 });
  });
});
