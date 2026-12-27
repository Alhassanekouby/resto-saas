import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { exportDashboardSchema } from '../domain/schemas';
import { canViewDashboard } from '../domain/permissions';
import { buildReport, daysBetween, exportFileName } from '../domain/report';
import { reportToXlsx, reportToPdf } from '../lib/exporters';
import { languageOf, localized } from '../i18n/translate';

/**
 * R1 — Extraction du tableau de bord d'un établissement en Excel ou en PDF,
 * sur la période choisie (366 jours au plus). Lecture seule.
 */
export const exportDashboard = onCall({ ...callableOptions, memory: '512MiB', timeoutSeconds: 120 },
  localized(async (request) => {
    const caller = requireCaller(request);
    const input = parseInput(exportDashboardSchema, request.data);
    enforce(canViewDashboard(caller.claims, input.companyId, input.restaurantId));
    if (daysBetween(input.from, input.to).length > 366) {
      throw new HttpsError('invalid-argument', 'Période trop longue (366 jours au maximum).');
    }
    const lang = languageOf(request.data);

    const companyRef = db.collection('companies').doc(input.companyId);
    const restaurantRef = companyRef.collection('restaurants').doc(input.restaurantId);
    const [company, restaurant, stats, sessions] = await Promise.all([
      companyRef.get(),
      restaurantRef.get(),
      restaurantRef.collection('daily_stats')
        .where('date', '>=', input.from).where('date', '<=', input.to).get(),
      restaurantRef.collection('cash_sessions')
        .where('businessDate', '>=', input.from).where('businessDate', '<=', input.to).get(),
    ]);
    if (!restaurant.exists) throw new HttpsError('not-found', 'Établissement introuvable.');

    const timezone = String(restaurant.get('timezone') ?? 'UTC');
    const generatedAt = new Intl.DateTimeFormat('fr-FR', {
      timeZone: timezone, dateStyle: 'short', timeStyle: 'short',
    }).format(new Date());

    const report = buildReport({
      companyName: String(company.get('commercialName') ?? ''),
      restaurantName: String(restaurant.get('name') ?? ''),
      currency: String(restaurant.get('currency') ?? ''),
      from: input.from,
      to: input.to,
      generatedAt,
      stats: stats.docs.map((d) => d.data()),
      sessions: sessions.docs.map((d) => d.data()),
    });

    const file = input.format === 'xlsx' ? await reportToXlsx(report, lang) : await reportToPdf(report, lang);
    return {
      fileName: exportFileName(report.restaurantName, input.from, input.to, input.format),
      mimeType: input.format === 'xlsx'
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
        : 'application/pdf',
      base64: file.toString('base64'),
    };
  }));
