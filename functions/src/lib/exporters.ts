/**
 * Fichiers d'extraction du tableau de bord : Excel (.xlsx) et PDF.
 * Couleurs de la marque : vert 0B6E4F, jaune F5B800, bleu 1565C0.
 */
import ExcelJS from 'exceljs';
import PDFDocument from 'pdfkit';
import { Language } from '../i18n/translate';
import { Report, label, methodLabel, channelLabel, money } from '../domain/report';

const GREEN = '0B6E4F';
const YELLOW = 'F5B800';
const BLUE_LIGHT = 'DCEAFB';

// ---------------------------------------------------------------------------
// Excel
// ---------------------------------------------------------------------------
export async function reportToXlsx(r: Report, lang: Language): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.creator = 'Resto SaaS';
  wb.created = new Date();
  const amountFmt = `#,##0 "${r.currency.replace(/"/g, '')}"`;

  function sheet(name: string, columns: { header: string; width: number; money?: boolean }[]) {
    const ws = wb.addWorksheet(name.slice(0, 31), { views: [{ state: 'frozen', ySplit: 1 }] });
    ws.columns = columns.map((c) => ({
      header: c.header, width: c.width, style: c.money ? { numFmt: amountFmt } : {},
    }));
    const head = ws.getRow(1);
    head.font = { bold: true, color: { argb: 'FFFFFFFF' } };
    head.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${GREEN}` } };
    head.alignment = { vertical: 'middle' };
    head.height = 22;
    head.eachCell((c) => {
      c.border = { bottom: { style: 'thick', color: { argb: `FF${YELLOW}` } } };
    });
    return ws;
  }
  const stripe = (ws: ExcelJS.Worksheet) => ws.eachRow((row, n) => {
    if (n > 1 && n % 2 === 1) row.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${BLUE_LIGHT}` } };
  });

  // Synthèse
  const s = sheet(label(lang, 'summary'), [
    { header: label(lang, 'indicator'), width: 34 },
    { header: label(lang, 'value'), width: 28 },
  ]);
  s.addRows([
    [label(lang, 'company'), r.companyName],
    [label(lang, 'restaurant'), r.restaurantName],
    [label(lang, 'period'), label(lang, 'periodValue', [r.from, r.to])],
    [label(lang, 'currency'), r.currency],
    [label(lang, 'generated'), r.generatedAt],
    [],
  ]);
  const kpiRows: [string, number, boolean][] = [
    [label(lang, 'revenue'), r.kpis.revenue, true],
    [label(lang, 'orders'), r.kpis.ordersCount, false],
    [label(lang, 'basket'), r.kpis.averageBasket, true],
    [label(lang, 'vat'), r.kpis.vatCollected, true],
    [label(lang, 'refunds'), r.kpis.refundsTotal, true],
    [label(lang, 'cancellations'), r.kpis.cancelledCount, false],
    [label(lang, 'tips'), r.kpis.tipsTotal, true],
    [label(lang, 'platformFees'), r.kpis.platformFeesTotal, true],
  ];
  for (const [k, v, isMoney] of kpiRows) {
    const row = s.addRow([k, v]);
    row.getCell(2).numFmt = isMoney ? amountFmt : '#,##0';
    row.getCell(1).font = { bold: true };
  }

  // Par jour (avec ligne de total)
  const d = sheet(label(lang, 'byDay'), [
    { header: label(lang, 'date'), width: 14 },
    { header: label(lang, 'revenue'), width: 24, money: true },
    { header: label(lang, 'orders'), width: 12 },
    { header: label(lang, 'paidOrders'), width: 18 },
    { header: label(lang, 'vat'), width: 20, money: true },
    { header: label(lang, 'refunds'), width: 20, money: true },
    { header: label(lang, 'cancellations'), width: 14 },
  ]);
  for (const x of r.days) {
    d.addRow([x.date, x.revenue, x.ordersCount, x.paidOrders, x.vatCollected, x.refundsTotal, x.cancelledCount]);
  }
  stripe(d);
  if (r.days.length > 0) {
    const last = r.days.length + 1;
    const total = d.addRow([
      'Total',
      { formula: `SUM(B2:B${last})` }, { formula: `SUM(C2:C${last})` }, { formula: `SUM(D2:D${last})` },
      { formula: `SUM(E2:E${last})` }, { formula: `SUM(F2:F${last})` }, { formula: `SUM(G2:G${last})` },
    ]);
    total.font = { bold: true };
    total.eachCell((c) => { c.border = { top: { style: 'thick', color: { argb: `FF${YELLOW}` } } }; });
  }

  // Moyens de paiement
  const m = sheet(label(lang, 'byMethod'), [
    { header: label(lang, 'method'), width: 22 },
    { header: label(lang, 'amount'), width: 24, money: true },
  ]);
  for (const x of r.methods) m.addRow([methodLabel(lang, x.code), x.amount]);
  stripe(m);

  // Canaux
  const c = sheet(label(lang, 'byChannel'), [
    { header: label(lang, 'channel'), width: 22 },
    { header: label(lang, 'orders'), width: 14 },
  ]);
  for (const x of r.channels) c.addRow([channelLabel(lang, x.code), x.count]);
  stripe(c);

  // Produits
  const p = sheet(label(lang, 'products'), [
    { header: label(lang, 'product'), width: 36 },
    { header: label(lang, 'quantity'), width: 12 },
    { header: label(lang, 'amount'), width: 24, money: true },
  ]);
  for (const x of r.products) p.addRow([x.name, x.quantity, x.amount]);
  stripe(p);

  // Caisse
  const k = sheet(label(lang, 'cash'), [
    { header: label(lang, 'date'), width: 14 },
    { header: label(lang, 'status'), width: 14 },
    { header: label(lang, 'float'), width: 20, money: true },
    { header: label(lang, 'expected'), width: 20, money: true },
    { header: label(lang, 'counted'), width: 20, money: true },
    { header: label(lang, 'difference'), width: 18, money: true },
  ]);
  for (const x of r.cash) {
    const row = k.addRow([x.date, label(lang, x.closed ? 'closed' : 'open'), x.openingFloat,
      x.expectedCash, x.countedCash, x.difference]);
    if (x.difference) row.getCell(6).font = { bold: true, color: { argb: 'FFC62828' } };
  }
  stripe(k);

  return Buffer.from(await wb.xlsx.writeBuffer());
}

// ---------------------------------------------------------------------------
// PDF (A4, polices standard : aucun fichier de police à embarquer)
// ---------------------------------------------------------------------------

/** Les polices PDF standard ne connaissent que l'alphabet latin. */
function latin(s: string): string {
  return s.replace(/[\u2018\u2019]/g, "'").replace(/[\u201C\u201D]/g, '"')
    .replace(/[\u2013\u2014]/g, '-').replace(/[\u00A0\u202F]/g, ' ')
    .replace(/[^\u0000-\u00FF€]/g, '');
}

export function reportToPdf(r: Report, lang: Language): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ size: 'A4', margin: 40, bufferPages: true, info: {
      Title: latin(`${label(lang, 'title')} - ${r.restaurantName}`), Author: 'Resto SaaS',
    } });
    const chunks: Buffer[] = [];
    doc.on('data', (b: Buffer) => chunks.push(b));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);

    const left = 40;
    const width = doc.page.width - 80;
    const bottom = () => doc.page.height - 60;
    const t = (s: string) => latin(s);
    const mo = (v: number) => money(v, r.currency);

    // En-tête : bandeau vert, filet jaune épais.
    doc.rect(0, 0, doc.page.width, 86).fill(`#${GREEN}`);
    doc.rect(0, 86, doc.page.width, 6).fill(`#${YELLOW}`);
    doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(20)
      .text(t(label(lang, 'title')), left, 22, { width });
    doc.font('Helvetica').fontSize(11)
      .text(t(`${r.companyName} - ${r.restaurantName}`), left, 50, { width });
    doc.fillColor('#14211B').fontSize(10).text(
      t(`${label(lang, 'period')} : ${label(lang, 'periodValue', [r.from, r.to])}   |   ${label(lang, 'generated')} ${r.generatedAt}`),
      left, 104, { width });
    doc.y = 128;

    function ensure(space: number) {
      if (doc.y + space > bottom()) doc.addPage();
    }

    function heading(s: string) {
      ensure(60);
      doc.moveDown(0.6);
      const y = doc.y;
      doc.rect(left, y, 5, 16).fill(`#${YELLOW}`);
      doc.fillColor(`#${GREEN}`).font('Helvetica-Bold').fontSize(13).text(t(s), left + 12, y + 1, { width });
      doc.moveDown(0.4);
    }

    // Tableau simple, en-tête répété à chaque nouvelle page.
    function table(cols: { title: string; w: number; right?: boolean }[], rows: string[][]) {
      const scale = width / cols.reduce((a, c) => a + c.w, 0);
      const ws = cols.map((c) => c.w * scale);
      const rowH = 18;
      const drawHead = () => {
        let x = left;
        const y = doc.y;
        doc.rect(left, y, width, rowH + 2).fill(`#${GREEN}`);
        doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(9);
        cols.forEach((c, i) => {
          doc.text(t(c.title), x + 4, y + 5, { width: ws[i] - 8, align: c.right ? 'right' : 'left', lineBreak: false, ellipsis: true });
          x += ws[i];
        });
        doc.y = y + rowH + 2;
      };
      if (rows.length === 0) {
        doc.fillColor('#555555').font('Helvetica-Oblique').fontSize(10).text(t(label(lang, 'none')), left, doc.y, { width });
        return;
      }
      ensure(rowH * 3);
      drawHead();
      rows.forEach((row, n) => {
        if (doc.y + rowH > bottom()) { doc.addPage(); drawHead(); }
        const y = doc.y;
        if (n % 2 === 1) doc.rect(left, y, width, rowH).fill(`#${BLUE_LIGHT}`);
        doc.fillColor('#14211B').font(row[0] === 'Total' ? 'Helvetica-Bold' : 'Helvetica').fontSize(9);
        let x = left;
        row.forEach((cell, i) => {
          doc.text(t(cell), x + 4, y + 5, { width: ws[i] - 8, align: cols[i].right ? 'right' : 'left', lineBreak: false, ellipsis: true });
          x += ws[i];
        });
        doc.y = y + rowH;
      });
    }

    heading(label(lang, 'summary'));
    table([{ title: label(lang, 'indicator'), w: 3 }, { title: label(lang, 'value'), w: 2, right: true }], [
      [label(lang, 'revenue'), mo(r.kpis.revenue)],
      [label(lang, 'orders'), String(r.kpis.ordersCount)],
      [label(lang, 'basket'), mo(r.kpis.averageBasket)],
      [label(lang, 'vat'), mo(r.kpis.vatCollected)],
      [label(lang, 'refunds'), mo(r.kpis.refundsTotal)],
      [label(lang, 'cancellations'), String(r.kpis.cancelledCount)],
      [label(lang, 'tips'), mo(r.kpis.tipsTotal)],
      [label(lang, 'platformFees'), mo(r.kpis.platformFeesTotal)],
    ]);

    heading(label(lang, 'byDay'));
    const dayRows = r.days.map((x) => [x.date, mo(x.revenue), String(x.ordersCount), mo(x.vatCollected),
      mo(x.refundsTotal), String(x.cancelledCount)]);
    if (dayRows.length > 1) {
      dayRows.push(['Total', mo(r.kpis.revenue), String(r.kpis.ordersCount), mo(r.kpis.vatCollected),
        mo(r.kpis.refundsTotal), String(r.kpis.cancelledCount)]);
    }
    table([
      { title: label(lang, 'date'), w: 2 }, { title: label(lang, 'revenue'), w: 3, right: true },
      { title: label(lang, 'orders'), w: 2.1, right: true }, { title: label(lang, 'vat'), w: 2.5, right: true },
      { title: label(lang, 'refunds'), w: 2.7, right: true }, { title: label(lang, 'cancellations'), w: 2.1, right: true },
    ], dayRows);

    heading(label(lang, 'byMethod'));
    table([{ title: label(lang, 'method'), w: 3 }, { title: label(lang, 'amount'), w: 2, right: true }],
      r.methods.map((x) => [methodLabel(lang, x.code), mo(x.amount)]));

    heading(label(lang, 'byChannel'));
    table([{ title: label(lang, 'channel'), w: 3 }, { title: label(lang, 'orders'), w: 2, right: true }],
      r.channels.map((x) => [channelLabel(lang, x.code), String(x.count)]));

    heading(label(lang, 'products'));
    table([{ title: label(lang, 'product'), w: 4 }, { title: label(lang, 'quantity'), w: 1.4, right: true },
      { title: label(lang, 'amount'), w: 2.2, right: true }],
      r.products.map((x) => [x.name, String(x.quantity), mo(x.amount)]));

    heading(label(lang, 'cash'));
    table([
      { title: label(lang, 'date'), w: 2 }, { title: label(lang, 'status'), w: 1.8 },
      { title: label(lang, 'float'), w: 2.4, right: true }, { title: label(lang, 'expected'), w: 2.4, right: true },
      { title: label(lang, 'counted'), w: 2.4, right: true }, { title: label(lang, 'difference'), w: 2.2, right: true },
    ], r.cash.map((x) => [x.date, label(lang, x.closed ? 'closed' : 'open'), mo(x.openingFloat),
      x.expectedCash === null ? '-' : mo(x.expectedCash), x.countedCash === null ? '-' : mo(x.countedCash),
      x.difference === null ? '-' : mo(x.difference)]));

    // Numéros de page.
    const range = doc.bufferedPageRange();
    for (let i = 0; i < range.count; i++) {
      doc.switchToPage(range.start + i);
      doc.page.margins.bottom = 0; // le pied de page ne doit pas créer de page
      doc.fillColor('#555555').font('Helvetica').fontSize(8).text(
        t(label(lang, 'page', [i + 1, range.count])), left, doc.page.height - 40,
        { width, align: 'right', lineBreak: false });
    }
    doc.end();
  });
}
