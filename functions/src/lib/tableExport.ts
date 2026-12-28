/**
 * Exports génériques en tableaux (Excel et PDF), aux couleurs de la marque.
 * Utilisé par l'export des commissions de la plateforme.
 */
import ExcelJS from 'exceljs';
import PDFDocument from 'pdfkit';

const GREEN = '0B6E4F';
const YELLOW = 'F5B800';
const BLUE_LIGHT = 'DCEAFB';

/** wrap : texte sur plusieurs lignes dans la cellule (liste de numéros…). */
export interface Column { header: string; width: number; money?: boolean; right?: boolean; wrap?: boolean }
export interface Table { title: string; columns: Column[]; rows: (string | number | null)[][] }

const latin = (s: string) => s.replace(/[\u2018\u2019]/g, "'").replace(/[\u201C\u201D]/g, '"')
  .replace(/[\u2013\u2014]/g, '-').replace(/[\u00A0\u202F]/g, ' ').replace(/[^\u0000-\u00FF€]/g, '');

export function money(amount: number, currency: string): string {
  const digits = Math.abs(Math.round(amount)).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
  return `${amount < 0 ? '-' : ''}${digits}${currency ? ` ${currency}` : ''}`;
}

export async function tablesToXlsx(meta: [string, string][], tables: Table[]): Promise<Buffer> {
  const wb = new ExcelJS.Workbook();
  wb.creator = 'Resto SaaS';
  wb.created = new Date();
  tables.forEach((t, i) => {
    const ws = wb.addWorksheet(t.title.slice(0, 31), { views: [{ state: 'frozen', ySplit: i === 0 ? meta.length + 2 : 1 }] });
    if (i === 0) {
      for (const [k, v] of meta) {
        const row = ws.addRow([k, v]);
        row.getCell(1).font = { bold: true };
      }
      ws.addRow([]);
    }
    const head = ws.addRow(t.columns.map((c) => c.header));
    head.font = { bold: true, color: { argb: 'FFFFFFFF' } };
    head.eachCell((c) => {
      c.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${GREEN}` } };
      c.border = { bottom: { style: 'thick', color: { argb: `FF${YELLOW}` } } };
    });
    t.columns.forEach((c, j) => {
      ws.getColumn(j + 1).width = c.width;
      if (c.money) ws.getColumn(j + 1).numFmt = '#,##0';
      if (c.wrap) ws.getColumn(j + 1).alignment = { wrapText: true, vertical: 'top' };
    });
    t.rows.forEach((r, n) => {
      const row = ws.addRow(r);
      if (n % 2 === 1) row.fill = { type: 'pattern', pattern: 'solid', fgColor: { argb: `FF${BLUE_LIGHT}` } };
    });
  });
  return Buffer.from(await wb.xlsx.writeBuffer());
}

export function tablesToPdf(title: string, meta: [string, string][], tables: Table[], pageLabel: (i: number, n: number) => string): Promise<Buffer> {
  return new Promise((resolve, reject) => {
    const doc = new PDFDocument({ size: 'A4', layout: 'landscape', margin: 36, bufferPages: true,
      info: { Title: latin(title), Author: 'Resto SaaS' } });
    const chunks: Buffer[] = [];
    doc.on('data', (b: Buffer) => chunks.push(b));
    doc.on('end', () => resolve(Buffer.concat(chunks)));
    doc.on('error', reject);
    const left = 36;
    const width = doc.page.width - 72;
    const bottom = () => doc.page.height - 50;

    doc.rect(0, 0, doc.page.width, 70).fill(`#${GREEN}`);
    doc.rect(0, 70, doc.page.width, 6).fill(`#${YELLOW}`);
    doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(18).text(latin(title), left, 24, { width });
    doc.fillColor('#14211B').font('Helvetica').fontSize(9)
      .text(latin(meta.map(([k, v]) => `${k} : ${v}`).join('   |   ')), left, 86, { width });
    doc.y = 110;

    for (const t of tables) {
      if (doc.y + 70 > bottom()) doc.addPage();
      doc.moveDown(0.5);
      const hy = doc.y;
      doc.rect(left, hy, 5, 15).fill(`#${YELLOW}`);
      doc.fillColor(`#${GREEN}`).font('Helvetica-Bold').fontSize(12).text(latin(t.title), left + 12, hy + 1, { width });
      doc.moveDown(0.3);
      const scale = width / t.columns.reduce((a, c) => a + c.width, 0);
      const ws = t.columns.map((c) => c.width * scale);
      const rowH = 16;
      const drawHead = () => {
        const y = doc.y;
        doc.rect(left, y, width, rowH + 2).fill(`#${GREEN}`);
        doc.fillColor('#FFFFFF').font('Helvetica-Bold').fontSize(8);
        let x = left;
        t.columns.forEach((c, i) => {
          doc.text(latin(c.header), x + 3, y + 5, { width: ws[i] - 6, align: c.money || c.right ? 'right' : 'left', lineBreak: false, ellipsis: true });
          x += ws[i];
        });
        doc.y = y + rowH + 2;
      };
      if (t.rows.length === 0) {
        doc.fillColor('#555555').font('Helvetica-Oblique').fontSize(9).text('-', left, doc.y);
        continue;
      }
      drawHead();
      const cellText = (cell: string | number | null, c: Column) =>
        latin(cell === null || cell === undefined ? '' : (c.money && typeof cell === 'number' ? money(cell, '') : String(cell)));
      t.rows.forEach((r, n) => {
        // Hauteur de la ligne : la plus haute des cellules à plusieurs lignes.
        doc.font('Helvetica').fontSize(8);
        let h = rowH;
        r.forEach((cell, i) => {
          const c = t.columns[i];
          if (c.wrap) h = Math.max(h, doc.heightOfString(cellText(cell, c), { width: ws[i] - 6 }) + 8);
        });
        if (doc.y + h > bottom()) { doc.addPage(); drawHead(); }
        const y = doc.y;
        if (n % 2 === 1) doc.rect(left, y, width, h).fill(`#${BLUE_LIGHT}`);
        doc.fillColor('#14211B').font('Helvetica').fontSize(8);
        let x = left;
        r.forEach((cell, i) => {
          const c = t.columns[i];
          doc.text(cellText(cell, c), x + 3, y + 4, c.wrap
            ? { width: ws[i] - 6, align: 'left' }
            : { width: ws[i] - 6, align: c.money || c.right ? 'right' : 'left', lineBreak: false, ellipsis: true });
          x += ws[i];
        });
        doc.y = y + h;
      });
    }
    const range = doc.bufferedPageRange();
    for (let i = 0; i < range.count; i++) {
      doc.switchToPage(range.start + i);
      doc.page.margins.bottom = 0;
      doc.fillColor('#555555').font('Helvetica').fontSize(8)
        .text(latin(pageLabel(i + 1, range.count)), left, doc.page.height - 30, { width, align: 'right', lineBreak: false });
    }
    doc.end();
  });
}
