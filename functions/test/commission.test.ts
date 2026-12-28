import {
  commissionFrom, effectiveCommission, commissionAmount, feeForPayment, remittanceDueToday,
  groupForRemittance, commissionSummary, sameCommission, CommissionEntry,
} from '../src/domain/commission';
import { changeDue, closeSessionReport } from '../src/domain/payments';
import { paymentDelta } from '../src/domain/stats';
import { buildReceipt } from '../src/domain/receipt';
import { buildBill } from '../src/domain/bill';

const settings = commissionFrom({
  enabled: true, percentBp: 250, fixedByCurrency: { GNF: 1000, XOF: 100, bad: 5 }, showOnOrders: true,
  schedule: { frequency: 'monthly', monthDay: 5, dueDays: 10 },
});

describe('Commission de la plateforme', () => {
  it('réglages nettoyés (devises valides, bornes)', () => {
    expect(settings.fixedByCurrency).toEqual({ GNF: 1000, XOF: 100 });
    expect(commissionFrom(undefined).enabled).toBe(false);
    expect(commissionFrom({ percentBp: 99999 }).percentBp).toBe(5000);
  });

  it('pourcentage + montant fixe par devise', () => {
    const gnf = effectiveCommission(settings, null, 'GNF');
    expect(gnf).toEqual({ percentBp: 250, fixed: 1000, show: true });
    expect(commissionAmount(18000, gnf)).toBe(1450); // 2,5 % de 18 000 + 1 000
    const ngn = effectiveCommission(settings, null, 'NGN');
    expect(ngn).toEqual({ percentBp: 250, fixed: 0, show: true });
    expect(commissionAmount(0, gnf)).toBe(0);
  });

  it('exceptions par entreprise : taux particulier ou exonération', () => {
    expect(effectiveCommission(settings, { mode: 'custom', percentBp: 100, fixed: 0 }, 'GNF'))
      .toEqual({ percentBp: 100, fixed: 0, show: true });
    expect(effectiveCommission(settings, { mode: 'exempt' }, 'GNF')).toBeNull();
    expect(effectiveCommission({ ...settings, enabled: false }, null, 'GNF')).toBeNull();
  });

  it('perçue en entier avec le paiement qui solde la commande', () => {
    expect(feeForPayment({ settlesOrder: false, feeTotal: 1450, feePaid: 0, feePending: 0 })).toBe(0);
    expect(feeForPayment({ settlesOrder: true, feeTotal: 1450, feePaid: 0, feePending: 0 })).toBe(1450);
    expect(feeForPayment({ settlesOrder: true, feeTotal: 1450, feePaid: 1450, feePending: 0 })).toBe(0);
    expect(feeForPayment({ settlesOrder: true, feeTotal: 1450, feePaid: 0, feePending: 1450 })).toBe(0);
  });

  it('hors chiffre d\'affaires, comme le pourboire, et attendue dans le tiroir', () => {
    expect(paymentDelta('cash', 18000, 0, 1450)).toEqual({
      revenue: 18000, paymentsCount: 1, byMethod: { cash: 18000 },
      platformFeesTotal: 1450, platformFeesByMethod: { cash: 1450 },
    });
    expect(changeDue(18000 + 1450, 20000, 0)).toBe(550);
    const r = closeSessionReport(10000, [{ method: 'cash', kind: 'payment', amount: 18000, fee: 1450 }], 29450);
    expect(r).toMatchObject({ expectedCash: 29450, difference: 0, platformFeesTotal: 1450 });
  });

  it('ticket et addition : ligne séparée, hors total TTC', () => {
    const receipt = buildReceipt(
      { legalName: 'SARL', taxIdLabel: 'NIF', taxId: '1', rccm: 'R' }, { name: 'Kaloum' },
      { id: 'o', displayNumber: '1', orderType: 'takeaway', tableLabel: null, currency: 'GNF',
        total: 18000, vatTotal: 2746, vatBreakdown: [], lines: [] },
      [{ id: 'p', method: 'cash', amount: 18000, fee: 1450, tip: 500 }], 'T-1', 'x',
    );
    expect(receipt).toMatchObject({ total: 18000, platformFee: 1450, tipTotal: 500, totalPaid: 19950 });
    const bill = buildBill({ order: { total: 18000, platformFee: 1450, platformFeePaid: 0, paidAmount: 0 },
      restaurant: {}, company: {}, issuedAtIso: 'x', billNumber: 1 });
    expect(bill).toMatchObject({ remaining: 18000, platformFeeDue: 1450, totalToPay: 19450 });
  });

  it('calendrier des demandes', () => {
    expect(remittanceDueToday(settings.schedule, '2027-01-05')).toBe(true);
    expect(remittanceDueToday(settings.schedule, '2027-01-06')).toBe(false);
    expect(remittanceDueToday({ ...settings.schedule, frequency: 'weekly', weekday: 1 }, '2027-01-04')).toBe(true); // lundi
    expect(remittanceDueToday({ ...settings.schedule, frequency: 'manual' }, '2027-01-05')).toBe(false);
  });

  it('demandes groupées par devise, bilan par entreprise', () => {
    const entries: (CommissionEntry & { id: string; companyName: string })[] = [
      { id: 'a', companyId: 'c1', companyName: 'Mariam', currency: 'GNF', amount: 1450, businessDate: '2027-01-02', status: 'collected' },
      { id: 'b', companyId: 'c1', companyName: 'Mariam', currency: 'GNF', amount: 1000, businessDate: '2027-01-01', status: 'collected' },
      { id: 'c', companyId: 'c1', companyName: 'Mariam', currency: 'GNF', amount: 500, businessDate: '2027-01-03', status: 'remitted' },
      { id: 'd', companyId: 'c1', companyName: 'Mariam', currency: 'GNF', amount: 300, businessDate: '2027-01-03', status: 'waived' },
    ];
    expect(groupForRemittance(entries)).toEqual([
      { currency: 'GNF', amount: 2450, ids: ['a', 'b'], from: '2027-01-01', to: '2027-01-02' },
    ]);
    expect(commissionSummary(entries)).toEqual([{
      companyId: 'c1', companyName: 'Mariam', currency: 'GNF', collected: 2950, toRequest: 2450,
      requested: 0, remitted: 500, waived: 300, count: 4,
    }]);
  });

  it('comparaison sans dépendre de l\'ordre des clés', () => {
    expect(sameCommission({ show: true, fixed: 1000, percentBp: 250 }, { percentBp: 250, fixed: 1000, show: true })).toBe(true);
    expect(sameCommission(null, null)).toBe(true);
    expect(sameCommission(undefined, { percentBp: 1, fixed: 0, show: true })).toBe(false);
  });
});
