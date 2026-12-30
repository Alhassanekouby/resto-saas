/**
 * Commission de la plateforme : réglages (super administrateur), exceptions
 * par entreprise, demandes de reversement (manuelles ou selon le calendrier),
 * déclaration du paiement par l'entreprise, confirmation par l'éditeur,
 * abandon d'une commission, export Excel / PDF.
 */
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { onDocumentWritten } from 'firebase-functions/v2/firestore';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, callableOptions, enforce } from '../lib/callable';
import { canViewDashboard } from '../domain/permissions';
import { writeAudit } from '../lib/audit';
import { tablesToXlsx, tablesToPdf, Table } from '../lib/tableExport';
import {
  saveCommissionSettingsSchema, setCompanyCommissionSchema, createRemittanceSchema, remittanceActionSchema,
  cancelRemittanceSchema, waiveCommissionSchema, exportCommissionsSchema, remittanceTrackingSchema, paymentOptionsSchema,
} from '../domain/schemas';
import {
  commissionFrom, effectiveCommission, groupForRemittance, remittanceDueToday, addDays, commissionSummary,
  CommissionEntry, CommissionOverride, sameCommission,
  remittanceTracking, TrackingRemittance, TrackingEntry, TrackingStatus,
} from '../domain/commission';
import { businessDate } from '../domain/orders';
import { languageOf, localized, Language } from '../i18n/translate';

const settingsRef = () => db.collection('platform').doc('settings');
const commissions = () => db.collection('commissions');
const remittances = () => db.collection('commission_remittances');

/** Jour de référence de la plateforme (Afrique de l'Ouest : UTC). */
const platformToday = () => businessDate(new Date(), 'UTC');

function requireSuperAdmin(request: CallableRequest) {
  const caller = requireCaller(request);
  if (caller.claims.role !== 'super_admin') {
    throw new HttpsError('permission-denied', 'Réservé au super administrateur de la plateforme.');
  }
  return caller;
}

/** Écritures par paquets (limite Firestore : 500 opérations par lot). */
async function updateInBatches(refs: FirebaseFirestore.DocumentReference[], data: Record<string, unknown>) {
  for (let i = 0; i < refs.length; i += 400) {
    const batch = db.batch();
    for (const ref of refs.slice(i, i + 400)) batch.update(ref, data);
    await batch.commit();
  }
}

/**
 * Recopie la commission applicable sur chaque établissement (lecture
 * publique), pour que le menu client affiche les frais avant la commande.
 * Le calcul qui fait foi reste celui du serveur à la commande.
 */
export async function syncRestaurantsCommission(companyId?: string): Promise<void> {
  const settings = commissionFrom((await settingsRef().get()).get('commission'));
  const companies = companyId
    ? [await db.collection('companies').doc(companyId).get()]
    : (await db.collection('companies').get()).docs;
  for (const c of companies) {
    if (!c.exists) continue;
    const restaurants = await c.ref.collection('restaurants').get();
    for (const r of restaurants.docs) {
      const eff = effectiveCommission(settings, c.get('commissionOverride') as CommissionOverride | undefined,
        String(r.get('currency') ?? ''));
      if (!sameCommission(r.get('platformCommission'), eff)) {
        await r.ref.update({ platformCommission: eff });
      }
    }
  }
}

// ---------------------------------------------------------------------------
// Réglages
// ---------------------------------------------------------------------------
export const saveCommissionSettings = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(saveCommissionSettingsSchema, request.data);
  const settings = commissionFrom(input);
  await settingsRef().set({
    commission: { ...settings, updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid },
  }, { merge: true });
  await syncRestaurantsCommission();
  return settings;
}));

export const setCompanyCommission = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(setCompanyCommissionSchema, request.data);
  const ref = db.collection('companies').doc(input.companyId);
  if (!(await ref.get()).exists) throw new HttpsError('not-found', 'Entreprise introuvable.');
  const override: CommissionOverride | null = input.mode === 'default' ? null : {
    mode: input.mode,
    ...(input.mode === 'custom' ? { percentBp: input.percentBp ?? 0, fixed: input.fixed ?? 0 } : {}),
  };
  const batch = db.batch();
  batch.update(ref, { commissionOverride: override, updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid });
  writeAudit(batch, {
    companyId: input.companyId, action: 'commission.override_set', actor: caller,
    targetType: 'company', targetId: input.companyId, details: { override },
  });
  await batch.commit();
  await syncRestaurantsCommission(input.companyId);
  return { override };
}));

// ---------------------------------------------------------------------------
// Demandes de reversement
// ---------------------------------------------------------------------------
async function createRemittancesFor(
  companyId: string, upTo: string, dueDays: number, requestedBy: string, note: string | null,
): Promise<{ id: string; currency: string; amount: number }[]> {
  const snap = await commissions().where('companyId', '==', companyId).where('status', '==', 'collected')
    .where('businessDate', '<=', upTo).get();
  if (snap.empty) return [];
  const company = await db.collection('companies').doc(companyId).get();
  const entries = snap.docs.map((d) => ({ id: d.id, ...(d.data() as CommissionEntry) }));
  const created: { id: string; currency: string; amount: number }[] = [];
  const today = platformToday();
  for (const g of groupForRemittance(entries)) {
    const ref = remittances().doc();
    await ref.set({
      id: ref.id,
      companyId,
      companyName: String(company.get('commercialName') ?? ''),
      currency: g.currency,
      amount: g.amount,
      entriesCount: g.ids.length,
      periodFrom: g.from,
      periodTo: g.to,
      status: 'requested',
      dueDate: addDays(today, dueDays),
      note,
      requestedBy,
      requestedAt: FieldValue.serverTimestamp(),
    });
    await updateInBatches(g.ids.map((id) => commissions().doc(id)), { status: 'requested', remittanceId: ref.id });
    created.push({ id: ref.id, currency: g.currency, amount: g.amount });
  }
  return created;
}

/** Super administrateur : demande de reversement pour une entreprise. */
export const createRemittance = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(createRemittanceSchema, request.data);
  const settings = commissionFrom((await settingsRef().get()).get('commission'));
  const created = await createRemittancesFor(input.companyId, input.upTo,
    input.dueDays ?? settings.schedule.dueDays, caller.uid, input.note ?? null);
  if (created.length === 0) throw new HttpsError('failed-precondition', 'Aucune commission à réclamer sur cette période.');
  return { created };
}));

/**
 * Toutes les entreprises : commissions perçues jusqu'au jour indiqué.
 * Calendrier : jusqu'à hier (journées complètes). Lancement manuel :
 * jusqu'à aujourd'hui inclus, pour réclamer aussi les commissions du jour.
 */
async function remittanceCycle(requestedBy: string, upTo: string): Promise<number> {
  const settings = commissionFrom((await settingsRef().get()).get('commission'));
  const pending = await commissions().where('status', '==', 'collected').where('businessDate', '<=', upTo).get();
  const companyIds = [...new Set(pending.docs.map((d) => String(d.get('companyId'))))];
  let count = 0;
  for (const id of companyIds) count += (await createRemittancesFor(id, upTo, settings.schedule.dueDays, requestedBy, null)).length;
  await settingsRef().set({ commission: { lastCycleAt: FieldValue.serverTimestamp(), lastCycleCount: count } }, { merge: true });
  return count;
}

/** Super administrateur : lancer les demandes maintenant pour toutes les entreprises. */
export const runRemittanceCycle = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  return { created: await remittanceCycle(caller.uid, platformToday()) };
}));

/** Calendrier : chaque jour à 6 h (UTC), demandes émises si c'est le jour prévu. */
export const scheduledRemittances = onSchedule(
  { schedule: '0 6 * * *', timeZone: 'UTC', region: 'europe-west1' },
  async () => {
    const settings = commissionFrom((await settingsRef().get()).get('commission'));
    if (!settings.enabled || !remittanceDueToday(settings.schedule, platformToday())) return;
    await remittanceCycle('schedule', addDays(platformToday(), -1));
  },
);

/** Entreprise (administrateur ou propriétaire) : déclarer le paiement d'une demande. */
export const declareRemittancePayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(remittanceActionSchema, request.data);
  const ref = remittances().doc(input.remittanceId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Demande de reversement introuvable.');
  const companyId = String(snap.get('companyId'));
  if (caller.claims.companyId !== companyId || !['company_admin', 'owner'].includes(String(caller.claims.role))) {
    throw new HttpsError('permission-denied', 'Seuls l\'administrateur et le propriétaire de l\'entreprise déclarent un paiement.');
  }
  if (snap.get('status') !== 'requested') throw new HttpsError('failed-precondition', 'Cette demande n\'attend pas de paiement.');
  if (!input.reference) throw new HttpsError('invalid-argument', 'Indiquez la référence du paiement (transaction, virement…).');
  const batch = db.batch();
  batch.update(ref, {
    status: 'declared',
    declared: { method: input.method ?? null, reference: input.reference, note: input.note ?? null, by: caller.uid, at: Timestamp.now() },
  });
  writeAudit(batch, {
    companyId, action: 'commission.remittance_declared', actor: caller,
    targetType: 'remittance', targetId: ref.id, details: { reference: input.reference, amount: snap.get('amount') },
  });
  await batch.commit();
  return { status: 'declared' };
}));

/** Super administrateur : confirmer l'encaissement d'une demande. */
export const confirmRemittance = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(remittanceActionSchema, request.data);
  const ref = remittances().doc(input.remittanceId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Demande de reversement introuvable.');
  if (!['requested', 'declared'].includes(String(snap.get('status')))) {
    throw new HttpsError('failed-precondition', 'Cette demande est déjà soldée ou annulée.');
  }
  await ref.update({
    status: 'paid',
    paid: {
      method: input.method ?? snap.get('declared.method') ?? null,
      reference: input.reference ?? snap.get('declared.reference') ?? null,
      note: input.note ?? null, by: caller.uid, at: Timestamp.now(),
    },
  });
  const entries = await commissions().where('remittanceId', '==', ref.id).get();
  await updateInBatches(entries.docs.map((d) => d.ref), { status: 'remitted' });
  return { status: 'paid' };
}));

/** Super administrateur : annuler une demande (les commissions redeviennent à réclamer). */
export const cancelRemittance = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(cancelRemittanceSchema, request.data);
  const ref = remittances().doc(input.remittanceId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Demande de reversement introuvable.');
  if (snap.get('status') === 'paid') throw new HttpsError('failed-precondition', 'Une demande payée ne peut plus être annulée.');
  await ref.update({ status: 'cancelled', cancelReason: input.reason, cancelledBy: caller.uid, cancelledAt: Timestamp.now() });
  const entries = await commissions().where('remittanceId', '==', ref.id).get();
  await updateInBatches(entries.docs.map((d) => d.ref), { status: 'collected', remittanceId: null });
  return { status: 'cancelled' };
}));

/** Super administrateur : abandonner une commission (remboursement, geste commercial…). */
export const waiveCommission = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(waiveCommissionSchema, request.data);
  const ref = commissions().doc(input.commissionId);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Commission introuvable.');
  if (snap.get('status') !== 'collected') {
    throw new HttpsError('failed-precondition', 'Seule une commission pas encore réclamée peut être abandonnée.');
  }
  await ref.update({ status: 'waived', waivedReason: input.reason, waivedBy: caller.uid, waivedAt: Timestamp.now() });
  return { status: 'waived' };
}));

// ---------------------------------------------------------------------------
// Export Excel / PDF
// ---------------------------------------------------------------------------
const L: Record<string, [string, string, string, string]> = {
  title: ['Commissions de la plateforme', 'Platform fees', 'Comisiones de la plataforma', 'Comissões da plataforma'],
  period: ['Période', 'Period', 'Periodo', 'Período'],
  generated: ['Extrait le', 'Exported on', 'Extraído el', 'Extraído em'],
  summary: ['Synthèse', 'Summary', 'Resumen', 'Resumo'],
  transactions: ['Transactions', 'Transactions', 'Transacciones', 'Transações'],
  remittances: ['Demandes de reversement', 'Remittance requests', 'Solicitudes de reembolso', 'Pedidos de reembolso'],
  company: ['Entreprise', 'Company', 'Empresa', 'Empresa'],
  restaurant: ['Établissement', 'Restaurant', 'Establecimiento', 'Estabelecimento'],
  currency: ['Devise', 'Currency', 'Moneda', 'Moeda'],
  collected: ['Perçu', 'Collected', 'Cobrado', 'Cobrado'],
  toRequest: ['À réclamer', 'To request', 'Por reclamar', 'A reclamar'],
  requested: ['Réclamé', 'Requested', 'Reclamado', 'Reclamado'],
  remitted: ['Reversé', 'Remitted', 'Reembolsado', 'Reembolsado'],
  waived: ['Abandonné', 'Waived', 'Condonado', 'Perdoado'],
  count: ['Nombre', 'Count', 'Número', 'Número'],
  date: ['Date', 'Date', 'Fecha', 'Data'],
  order: ['Commande', 'Order', 'Pedido', 'Pedido'],
  orderTotal: ['Total commande', 'Order total', 'Total pedido', 'Total pedido'],
  amount: ['Commission', 'Fee', 'Comisión', 'Comissão'],
  method: ['Moyen', 'Method', 'Medio', 'Meio'],
  status: ['Statut', 'Status', 'Estado', 'Estado'],
  due: ['Échéance', 'Due date', 'Vencimiento', 'Vencimento'],
  reference: ['Référence', 'Reference', 'Referencia', 'Referência'],
  page: ['Page {0} / {1}', 'Page {0} / {1}', 'Página {0} / {1}', 'Página {0} / {1}'],
  all: ['Toutes les entreprises', 'All companies', 'Todas las empresas', 'Todas as empresas'],
};
const IDX: Record<Language, number> = { fr: 0, en: 1, es: 2, pt: 3 };
const STATUS: Record<string, [string, string, string, string]> = {
  collected: L.toRequest, requested: L.requested, remitted: L.remitted, waived: L.waived,
  declared: ['Déclarée payée', 'Declared paid', 'Declarada pagada', 'Declarado pago'],
  paid: ['Payée', 'Paid', 'Pagada', 'Pago'],
  cancelled: ['Annulée', 'Cancelled', 'Cancelada', 'Cancelado'],
};

export const exportCommissions = onCall({ ...callableOptions, memory: '512MiB', timeoutSeconds: 120 },
  localized(async (request) => {
    requireSuperAdmin(request);
    const input = parseInput(exportCommissionsSchema, request.data);
    const lang = languageOf(request.data);
    const t = (k: string) => L[k][IDX[lang]];
    const st = (k: string) => (STATUS[k] ?? [k, k, k, k])[IDX[lang]];

    let q: FirebaseFirestore.Query = commissions();
    if (input.companyId) q = q.where('companyId', '==', input.companyId);
    q = q.where('businessDate', '>=', input.from).where('businessDate', '<=', input.to);
    const [entriesSnap, remSnap] = await Promise.all([
      q.get(),
      (input.companyId ? remittances().where('companyId', '==', input.companyId) : remittances()).get(),
    ]);
    const entries = entriesSnap.docs.map((d) => d.data() as CommissionEntry & Record<string, unknown>)
      .sort((a, b) => String(a.businessDate).localeCompare(String(b.businessDate)));
    const rems = remSnap.docs.map((d) => d.data())
      .filter((r) => String(r.periodTo) >= input.from && String(r.periodFrom) <= input.to)
      .sort((a, b) => String(a.periodFrom).localeCompare(String(b.periodFrom)));

    const summary = commissionSummary(entries as (CommissionEntry & { companyName?: string })[]);
    const tables: Table[] = [
      {
        title: t('summary'),
        columns: [
          { header: t('company'), width: 26 }, { header: t('currency'), width: 8 },
          { header: t('count'), width: 9, right: true }, { header: t('collected'), width: 14, money: true },
          { header: t('toRequest'), width: 14, money: true }, { header: t('requested'), width: 14, money: true },
          { header: t('remitted'), width: 14, money: true }, { header: t('waived'), width: 14, money: true },
        ],
        rows: summary.map((s) => [s.companyName, s.currency, s.count, s.collected, s.toRequest, s.requested, s.remitted, s.waived]),
      },
      {
        title: t('transactions'),
        columns: [
          { header: t('date'), width: 11 }, { header: t('company'), width: 20 }, { header: t('restaurant'), width: 18 },
          { header: t('order'), width: 9 }, { header: t('orderTotal'), width: 13, money: true },
          { header: t('amount'), width: 12, money: true }, { header: t('currency'), width: 7 },
          { header: t('method'), width: 11 }, { header: t('status'), width: 12 },
        ],
        rows: entries.map((e) => [String(e.businessDate), String(e.companyName ?? ''), String(e.restaurantName ?? ''),
          String(e.orderNumber ?? ''), Number(e.orderTotal ?? 0), e.amount, e.currency, String(e.method ?? ''), st(e.status)]),
      },
      {
        title: t('remittances'),
        columns: [
          { header: t('company'), width: 22 }, { header: t('period'), width: 20 }, { header: t('amount'), width: 13, money: true },
          { header: t('currency'), width: 7 }, { header: t('status'), width: 13 }, { header: t('due'), width: 11 },
          { header: t('reference'), width: 20 },
        ],
        rows: rems.map((r) => [String(r.companyName ?? ''), `${r.periodFrom} - ${r.periodTo}`, Number(r.amount ?? 0),
          String(r.currency ?? ''), st(String(r.status)), String(r.dueDate ?? ''),
          String((r.paid as Record<string, unknown> | undefined)?.reference ?? (r.declared as Record<string, unknown> | undefined)?.reference ?? '')]),
      },
    ];
    const companyLabel = input.companyId ? (summary[0]?.companyName ?? input.companyId) : t('all');
    const meta: [string, string][] = [
      [t('company'), companyLabel],
      [t('period'), `${input.from} - ${input.to}`],
      [t('generated'), new Date().toISOString().slice(0, 16).replace('T', ' ') + ' UTC'],
    ];
    const file = input.format === 'xlsx'
      ? await tablesToXlsx(meta, tables)
      : await tablesToPdf(t('title'), meta, tables, (i, n) => t('page').replace('{0}', String(i)).replace('{1}', String(n)));
    return {
      fileName: `commissions_${input.from}_${input.to}.${input.format}`,
      mimeType: input.format === 'xlsx'
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' : 'application/pdf',
      base64: file.toString('base64'),
    };
  }));

/**
 * Solde des commissions d'un établissement, lu par son tableau de bord :
 * cumul perçu et pas encore reversé (remis à zéro à chaque versement
 * confirmé) et dernier versement. Recalculé à chaque changement du registre.
 */
export async function refreshCommissionBalance(companyId: string, restaurantId: string): Promise<void> {
  const open = await commissions()
    .where('companyId', '==', companyId)
    .where('restaurantId', '==', restaurantId)
    .where('status', 'in', ['collected', 'requested'])
    .get();
  let due = 0;
  let requested = 0;
  let currency = '';
  for (const d of open.docs) {
    const amount = Number(d.get('amount') ?? 0);
    due += amount;
    if (d.get('status') === 'requested') requested += amount;
    currency = currency || String(d.get('currency') ?? '');
  }
  // Dernier versement confirmé de l'entreprise, et la part de cet établissement.
  const paid = await remittances().where('companyId', '==', companyId).where('status', '==', 'paid').get();
  let last: FirebaseFirestore.QueryDocumentSnapshot | null = null;
  for (const r of paid.docs) {
    const at = r.get('paid.at') as Timestamp | undefined;
    const best = last?.get('paid.at') as Timestamp | undefined;
    if (at && (!best || at.toMillis() > best.toMillis())) last = r;
  }
  let lastAmount = 0;
  if (last) {
    const part = await commissions().where('remittanceId', '==', last.id).get();
    for (const d of part.docs) {
      if (d.get('restaurantId') === restaurantId) lastAmount += Number(d.get('amount') ?? 0);
    }
    currency = currency || String(last.get('currency') ?? '');
  }
  await db.collection('companies').doc(companyId).collection('restaurants').doc(restaurantId)
    .collection('commission_balance').doc('current')
    .set({
      due,
      requested,
      count: open.size,
      currency,
      lastRemittedAt: last ? last.get('paid.at') : null,
      lastRemittedAmount: lastAmount,
      updatedAt: FieldValue.serverTimestamp(),
    });
}

/** Registre modifié (perçue, réclamée, reversée, abandonnée) : solde à jour. */
export const onCommissionWritten = onDocumentWritten(
  { document: 'commissions/{commissionId}', region: 'europe-west1' },
  async (event) => {
    const data = event.data?.after.exists ? event.data.after.data() : event.data?.before.data();
    if (!data?.companyId || !data?.restaurantId) return;
    const before = event.data?.before.exists ? event.data.before.data() : undefined;
    const after = event.data?.after.exists ? event.data.after.data() : undefined;
    if (before && after && before.status === after.status && before.amount === after.amount) return;
    await refreshCommissionBalance(String(data.companyId), String(data.restaurantId));
  },
);

// ---------------------------------------------------------------------------
// Suivi des versements : consultation et extraction (super administrateur)
// ---------------------------------------------------------------------------
const T: Record<string, [string, string, string, string]> = {
  title: ['Suivi des versements de commissions', 'Fee remittance tracking', 'Seguimiento de pagos de comisiones', 'Acompanhamento dos pagamentos de comissões'],
  byCompany: ['Synthèse par entreprise', 'Summary by company', 'Resumen por empresa', 'Resumo por empresa'],
  detail: ['Versements par établissement', 'Remittances by restaurant', 'Pagos por establecimiento', 'Pagamentos por estabelecimento'],
  requests: ['Demandes', 'Requests', 'Solicitudes', 'Pedidos'],
  paidAmount: ['Versé', 'Paid', 'Pagado', 'Pago'],
  pendingAmount: ['En attente', 'Pending', 'Pendiente', 'Pendente'],
  lateAmount: ['En retard', 'Overdue', 'Atrasado', 'Atrasado'],
  maxLate: ['Retard max (j)', 'Max delay (d)', 'Retraso máx. (d)', 'Atraso máx. (d)'],
  lastPaid: ['Dernier versement', 'Last payment', 'Último pago', 'Último pagamento'],
  ref: ['N° demande', 'Request no.', 'N.º solicitud', 'N.º pedido'],
  orders: ['Commandes incluses', 'Orders included', 'Pedidos incluidos', 'Pedidos incluídos'],
  requested: ['Demandée le', 'Requested on', 'Solicitada el', 'Pedido em'],
  paidOn: ['Payée le', 'Paid on', 'Pagada el', 'Pago em'],
  late: ['Retard (j)', 'Delay (d)', 'Retraso (d)', 'Atraso (d)'],
  paymentRef: ['Référence de paiement', 'Payment reference', 'Referencia de pago', 'Referência de pagamento'],
  filter: ['Statut', 'Status', 'Estado', 'Estado'],
};
const FILTERS: Record<string, [string, string, string, string]> = {
  all: ['Tous', 'All', 'Todos', 'Todos'],
  paid: ['Payées', 'Paid', 'Pagadas', 'Pagos'],
  pending: ['En attente', 'Pending', 'Pendientes', 'Pendentes'],
  late: ['En retard', 'Overdue', 'Atrasadas', 'Atrasados'],
  cancelled: ['Annulées', 'Cancelled', 'Canceladas', 'Cancelados'],
};

const dayOf = (v: unknown): string => (v instanceof Timestamp ? businessDate(v.toDate(), 'UTC') : '');

export const remittanceTrackingReport = onCall({ ...callableOptions, memory: '512MiB', timeoutSeconds: 120 },
  localized(async (request) => {
    requireSuperAdmin(request);
    const input = parseInput(remittanceTrackingSchema, request.data);
    const lang = languageOf(request.data);

    const remSnap = await (input.companyId ? remittances().where('companyId', '==', input.companyId) : remittances()).get();
    const rems: TrackingRemittance[] = remSnap.docs.map((d) => {
      const r = d.data();
      const declared = (r.declared ?? {}) as Record<string, unknown>;
      const paid = (r.paid ?? {}) as Record<string, unknown>;
      return {
        id: d.id,
        companyId: String(r.companyId ?? ''),
        companyName: String(r.companyName ?? ''),
        currency: String(r.currency ?? ''),
        amount: Number(r.amount ?? 0),
        status: String(r.status ?? 'requested') as TrackingStatus,
        periodFrom: String(r.periodFrom ?? ''),
        periodTo: String(r.periodTo ?? ''),
        requestedDate: dayOf(r.requestedAt) || String(r.periodTo ?? ''),
        dueDate: String(r.dueDate ?? ''),
        declaredReference: (declared.reference as string) ?? null,
        declaredMethod: (declared.method as string) ?? null,
        declaredDate: dayOf(declared.at) || null,
        paidReference: (paid.reference as string) ?? null,
        paidMethod: (paid.method as string) ?? null,
        paidDate: dayOf(paid.at) || null,
      };
    }).filter((r) => r.requestedDate >= input.from && r.requestedDate <= input.to);

    // Commandes de chaque demande (requêtes par lots de 30 identifiants).
    const entries: TrackingEntry[] = [];
    const ids = rems.map((r) => r.id);
    for (let i = 0; i < ids.length; i += 30) {
      const snap = await commissions().where('remittanceId', 'in', ids.slice(i, i + 30)).get();
      for (const d of snap.docs) {
        entries.push({
          remittanceId: String(d.get('remittanceId')),
          restaurantId: String(d.get('restaurantId') ?? ''),
          restaurantName: String(d.get('restaurantName') ?? ''),
          orderNumber: (d.get('orderNumber') ?? null) as string | number | null,
          amount: Number(d.get('amount') ?? 0),
        });
      }
    }
    const report = remittanceTracking(rems, entries, platformToday(), input.status);

    if (input.format === 'json') return report;

    const t = (k: string) => T[k][IDX[lang]];
    const l = (k: string) => L[k][IDX[lang]];
    const st = (k: string) => (STATUS[k] ?? [k, k, k, k])[IDX[lang]];
    const tables: Table[] = [
      {
        title: t('byCompany'),
        columns: [
          { header: l('company'), width: 24 }, { header: l('currency'), width: 8 },
          { header: t('requests'), width: 10, right: true }, { header: t('paidAmount'), width: 14, money: true },
          { header: t('pendingAmount'), width: 14, money: true }, { header: t('lateAmount'), width: 14, money: true },
          { header: t('maxLate'), width: 12, right: true }, { header: t('lastPaid'), width: 13 },
        ],
        rows: report.companies.map((c) => [c.companyName, c.currency, c.requests, c.paidAmount, c.pendingAmount,
          c.lateAmount, c.maxDaysLate, c.lastPaidDate]),
      },
      {
        title: t('detail'),
        columns: [
          { header: t('ref'), width: 9 }, { header: l('company'), width: 15 }, { header: l('restaurant'), width: 15 },
          { header: l('amount'), width: 11, money: true }, { header: l('currency'), width: 6 },
          { header: t('orders'), width: 22, wrap: true }, { header: l('status'), width: 11 },
          { header: t('requested'), width: 10 }, { header: l('due'), width: 10 }, { header: t('paidOn'), width: 10 },
          { header: t('late'), width: 7, right: true }, { header: l('method'), width: 10 },
          { header: t('paymentRef'), width: 15, wrap: true },
        ],
        rows: report.rows.map((r) => [r.reference, r.companyName, r.restaurantName, r.amount, r.currency,
          r.orders.join(', '), st(r.status), r.requestedDate, r.dueDate, r.paidDate, r.daysLate || '',
          r.method, r.paymentReference]),
      },
    ];
    const companyLabel = input.companyId ? (report.companies[0]?.companyName ?? input.companyId) : l('all');
    const meta: [string, string][] = [
      [l('company'), companyLabel],
      [l('period'), `${input.from} - ${input.to}`],
      [t('filter'), FILTERS[input.status][IDX[lang]]],
      [l('generated'), new Date().toISOString().slice(0, 16).replace('T', ' ') + ' UTC'],
    ];
    const file = input.format === 'xlsx'
      ? await tablesToXlsx(meta, tables)
      : await tablesToPdf(t('title'), meta, tables, (i, n) => l('page').replace('{0}', String(i)).replace('{1}', String(n)));
    return {
      fileName: `suivi_versements_${input.from}_${input.to}.${input.format}`,
      mimeType: input.format === 'xlsx'
        ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' : 'application/pdf',
      base64: file.toString('base64'),
    };
  }));

/**
 * Tableau de bord : (re)calcule le solde à reverser d'un établissement s'il
 * n'existe pas encore (commissions perçues avant l'activation du solde).
 */
export const commissionBalance = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(paymentOptionsSchema, request.data);
  enforce(canViewDashboard(caller.claims, input.companyId, input.restaurantId));
  await refreshCommissionBalance(input.companyId, input.restaurantId);
  return { ok: true };
}));
