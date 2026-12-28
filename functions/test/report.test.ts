import { buildReport, daysBetween, money, exportFileName, label } from '../src/domain/report';
import { reportToXlsx, reportToPdf } from '../src/lib/exporters';
import ExcelJS from 'exceljs';

const stats = [
  { date: '2026-12-24', revenue: 13500, ordersCount: 3, paidOrders: 2, paidOrdersTotal: 14500, vatCollected: 2059,
    refundsTotal: 1000, cancelledCount: 1, byMethod: { cash: 9000, orange_money: 4500 }, byChannel: { qr: 2, waiter: 1 },
    products: { p1: { name: 'Riz gras', quantity: 2, amount: 10000 }, p2: { name: 'Bissap', quantity: 3, amount: 4500 } } },
  { date: '2026-12-26', revenue: 5000, ordersCount: 1, paidOrders: 1, paidOrdersTotal: 5000, vatCollected: 763,
    byMethod: { cash: 5000 }, byChannel: { kiosk: 1 }, products: { p1: { name: 'Riz gras', quantity: 1, amount: 5000 } } },
];
const sessions = [{ businessDate: '2026-12-24', status: 'closed', openingFloat: 20000, countedCash: 28000,
  difference: -1000, report: { expectedCash: 29000 } }];

const report = buildReport({ companyName: 'Mariam', restaurantName: 'Chez Mariam — Kaloum', currency: 'GNF',
  from: '2026-12-24', to: '2026-12-26', generatedAt: '26/12/2026 18:00', stats, sessions });

describe('Extraction du tableau de bord', () => {
  it('additionne la période, jours vides compris', () => {
    expect(daysBetween('2026-12-30', '2027-01-02')).toEqual(['2026-12-30', '2026-12-31', '2027-01-01', '2027-01-02']);
    expect(report.days.map((d) => d.revenue)).toEqual([13500, 0, 5000]);
    expect(report.kpis).toEqual({ revenue: 18500, ordersCount: 4, averageBasket: 6500, vatCollected: 2822,
      refundsTotal: 1000, cancelledCount: 1, tipsTotal: 0, platformFeesTotal: 0 });
    expect(report.products[0]).toEqual({ name: 'Riz gras', quantity: 3, amount: 15000 });
    expect(report.methods[0]).toEqual({ code: 'cash', amount: 14000 });
    expect(report.cash[0]).toMatchObject({ expectedCash: 29000, difference: -1000 });
  });

  it('formats lisibles et nom de fichier sûr', () => {
    expect(money(1234567, 'GNF')).toBe('1 234 567 GNF');
    expect(money(-1000, 'XOF')).toBe('-1 000 XOF');
    expect(exportFileName('Chez Mariam — Kaloum', '2026-12-24', '2026-12-26', 'pdf'))
      .toBe('tableau-de-bord_chez-mariam-kaloum_2026-12-24_2026-12-26.pdf');
    expect(label('pt', 'periodValue', ['a', 'b'])).toBe('de a a b');
  });

  it('produit un classeur Excel lisible', async () => {
    const buf = await reportToXlsx(report, 'fr');
    const wb = new ExcelJS.Workbook();
    await wb.xlsx.load(buf as unknown as ExcelJS.Buffer);
    expect(wb.worksheets.map((w) => w.name)).toEqual(
      ['Synthèse', 'Par jour', 'Moyens de paiement', 'Canaux', 'Produits vendus', 'Sessions de caisse']);
    expect(wb.getWorksheet('Par jour')!.getCell('B2').value).toBe(13500);
    expect(wb.getWorksheet('Produits vendus')!.getCell('A2').value).toBe('Riz gras');
  });

  it('produit un PDF', async () => {
    const buf = await reportToPdf(report, 'en');
    expect(buf.subarray(0, 5).toString()).toBe('%PDF-');
    expect(buf.length).toBeGreaterThan(2000);
  });
});
