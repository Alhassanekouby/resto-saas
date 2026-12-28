/**
 * Commission de la plateforme (frais de service de l'éditeur).
 *
 *  - Payée par le CLIENT, en plus de l'addition, comme un pourboire :
 *    hors TVA, hors chiffre d'affaires du restaurant.
 *  - Montant = pourcentage du total TTC de la commande (après réduction)
 *    + montant fixe dans la devise de l'établissement (s'il est défini).
 *  - Réglage général de la plateforme, avec exceptions par entreprise
 *    (taux particulier ou exonération).
 *  - Perçue par le restaurant avec le paiement qui solde la commande, puis
 *    reversée à l'éditeur sur demande (calendrier ou demande manuelle).
 */

export interface RemittanceSchedule {
  /** manual : demandes faites à la main ; weekly / monthly : automatiques. */
  frequency: 'manual' | 'weekly' | 'monthly';
  /** Jour de la semaine (1 = lundi … 7 = dimanche) pour weekly. */
  weekday: number;
  /** Jour du mois (1 à 28) pour monthly. */
  monthDay: number;
  /** Délai de paiement accordé à l'entreprise, en jours. */
  dueDays: number;
}

export interface CommissionSettings {
  enabled: boolean;
  /** Pourcentage en points de base : 250 = 2,5 %. */
  percentBp: number;
  /** Montant fixe par commande, par devise (GNF, XOF…). */
  fixedByCurrency: Record<string, number>;
  /** Afficher la ligne « Frais de service » au client dans le panier. */
  showOnOrders: boolean;
  schedule: RemittanceSchedule;
}

export interface CommissionOverride {
  /** default : réglage général ; custom : taux particulier ; exempt : aucune commission. */
  mode: 'default' | 'custom' | 'exempt';
  percentBp?: number;
  fixed?: number;
}

export interface EffectiveCommission {
  percentBp: number;
  fixed: number;
  show: boolean;
}

export const DEFAULT_SCHEDULE: RemittanceSchedule = { frequency: 'manual', weekday: 1, monthDay: 1, dueDays: 7 };

export const DEFAULT_COMMISSION: CommissionSettings = {
  enabled: false,
  percentBp: 0,
  fixedByCurrency: {},
  showOnOrders: true,
  schedule: DEFAULT_SCHEDULE,
};

const int = (v: unknown, d = 0) => (typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : d);

export function commissionFrom(data: unknown): CommissionSettings {
  const d = (data ?? {}) as Record<string, unknown>;
  const fixed: Record<string, number> = {};
  if (d.fixedByCurrency && typeof d.fixedByCurrency === 'object') {
    for (const [k, v] of Object.entries(d.fixedByCurrency as Record<string, unknown>)) {
      const n = int(v);
      if (/^[A-Z]{3}$/.test(k) && n > 0) fixed[k] = n;
    }
  }
  const s = (d.schedule ?? {}) as Record<string, unknown>;
  const frequency = s.frequency === 'weekly' || s.frequency === 'monthly' ? s.frequency : 'manual';
  return {
    enabled: d.enabled === true,
    percentBp: Math.min(Math.max(int(d.percentBp), 0), 5000),
    fixedByCurrency: fixed,
    showOnOrders: d.showOnOrders !== false,
    schedule: {
      frequency,
      weekday: Math.min(Math.max(int(s.weekday, 1), 1), 7),
      monthDay: Math.min(Math.max(int(s.monthDay, 1), 1), 28),
      dueDays: Math.min(Math.max(int(s.dueDays, 7), 0), 90),
    },
  };
}

/** Commission applicable à un établissement (null : pas de commission). */
export function effectiveCommission(
  settings: CommissionSettings, override: CommissionOverride | undefined | null, currency: string,
): EffectiveCommission | null {
  if (!settings.enabled) return null;
  if (override?.mode === 'exempt') return null;
  const custom = override?.mode === 'custom';
  const percentBp = custom ? int(override?.percentBp) : settings.percentBp;
  const fixed = custom ? int(override?.fixed) : (settings.fixedByCurrency[currency] ?? 0);
  if (percentBp <= 0 && fixed <= 0) return null;
  return { percentBp, fixed, show: settings.showOnOrders };
}

/** Montant de la commission d'une commande (arrondi à l'unité). */
export function commissionAmount(orderTotal: number, c: EffectiveCommission | null): number {
  if (!c || orderTotal <= 0) return 0;
  return Math.round((orderTotal * c.percentBp) / 10000) + c.fixed;
}

/**
 * Part de commission à percevoir avec un paiement : elle est prise en
 * entier avec le paiement qui solde la commande (pas de répartition sur
 * les acomptes), moins ce qui est déjà perçu ou en attente (mobile money).
 */
export function feeForPayment(params: {
  settlesOrder: boolean;
  feeTotal: number;
  feePaid: number;
  feePending: number;
}): number {
  if (!params.settlesOrder) return 0;
  return Math.max(0, params.feeTotal - params.feePaid - params.feePending);
}

/** Les demandes automatiques sont-elles à émettre aujourd'hui ? */
export function remittanceDueToday(schedule: RemittanceSchedule, today: string): boolean {
  const d = new Date(`${today}T00:00:00Z`);
  if (schedule.frequency === 'weekly') {
    const weekday = d.getUTCDay() === 0 ? 7 : d.getUTCDay();
    return weekday === schedule.weekday;
  }
  if (schedule.frequency === 'monthly') return d.getUTCDate() === schedule.monthDay;
  return false;
}

export function addDays(day: string, days: number): string {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + days);
  return d.toISOString().slice(0, 10);
}

export interface CommissionEntry {
  companyId: string;
  currency: string;
  amount: number;
  businessDate: string;
  status: 'collected' | 'requested' | 'remitted' | 'waived';
}

/** Regroupe les commissions à réclamer par devise (une demande par devise). */
export function groupForRemittance(entries: (CommissionEntry & { id: string })[]) {
  const groups = new Map<string, { currency: string; amount: number; ids: string[]; from: string; to: string }>();
  for (const e of entries) {
    if (e.status !== 'collected') continue;
    const g = groups.get(e.currency) ?? { currency: e.currency, amount: 0, ids: [], from: e.businessDate, to: e.businessDate };
    g.amount += e.amount;
    g.ids.push(e.id);
    if (e.businessDate < g.from) g.from = e.businessDate;
    if (e.businessDate > g.to) g.to = e.businessDate;
    groups.set(e.currency, g);
  }
  return [...groups.values()].filter((g) => g.amount > 0);
}

/** Libellé affiché sur les documents. */
export const FEE_LABEL = 'Frais de service plateforme';

export interface SummaryRow {
  companyId: string;
  companyName: string;
  currency: string;
  /** Total perçu par le restaurant pour le compte de l'éditeur. */
  collected: number;
  /** Perçu, pas encore réclamé. */
  toRequest: number;
  /** Réclamé (demande en cours ou déclarée payée par l'entreprise). */
  requested: number;
  /** Reversé à l'éditeur (paiement confirmé). */
  remitted: number;
  /** Abandonné par l'éditeur (geste commercial, remboursement…). */
  waived: number;
  count: number;
}

/** Bilan des commissions par entreprise et par devise. */
export function commissionSummary(entries: (CommissionEntry & { companyName?: string })[]): SummaryRow[] {
  const rows = new Map<string, SummaryRow>();
  for (const e of entries) {
    const key = `${e.companyId}|${e.currency}`;
    const r = rows.get(key) ?? {
      companyId: e.companyId, companyName: e.companyName ?? '', currency: e.currency,
      collected: 0, toRequest: 0, requested: 0, remitted: 0, waived: 0, count: 0,
    };
    r.count += 1;
    if (e.status === 'waived') r.waived += e.amount;
    else {
      r.collected += e.amount;
      if (e.status === 'collected') r.toRequest += e.amount;
      if (e.status === 'requested') r.requested += e.amount;
      if (e.status === 'remitted') r.remitted += e.amount;
    }
    rows.set(key, r);
  }
  return [...rows.values()].sort((a, b) => a.companyName.localeCompare(b.companyName) || a.currency.localeCompare(b.currency));
}

/** Même commission ? (comparaison champ par champ : l'ordre des clés n'est pas garanti). */
export function sameCommission(a: unknown, b: EffectiveCommission | null): boolean {
  const x = a as Partial<EffectiveCommission> | null | undefined;
  if (!x || !b) return !x && !b;
  return x.percentBp === b.percentBp && x.fixed === b.fixed && x.show === b.show;
}

// ---------------------------------------------------------------------------
// Suivi des versements (tableau de bord du super administrateur)
// ---------------------------------------------------------------------------
export type TrackingStatus = 'requested' | 'declared' | 'paid' | 'cancelled';

export interface TrackingRemittance {
  id: string;
  companyId: string;
  companyName: string;
  currency: string;
  amount: number;
  status: TrackingStatus;
  periodFrom: string;
  periodTo: string;
  requestedDate: string;
  dueDate: string;
  declaredReference?: string | null;
  declaredMethod?: string | null;
  declaredDate?: string | null;
  paidReference?: string | null;
  paidMethod?: string | null;
  paidDate?: string | null;
}

export interface TrackingEntry {
  remittanceId: string;
  restaurantId: string;
  restaurantName: string;
  orderNumber: string | number | null;
  amount: number;
}

export interface TrackingRow {
  remittanceId: string;
  reference: string;
  companyId: string;
  companyName: string;
  restaurantId: string;
  restaurantName: string;
  currency: string;
  amount: number;
  orders: string[];
  period: string;
  requestedDate: string;
  dueDate: string;
  status: TrackingStatus;
  late: boolean;
  daysLate: number;
  method: string;
  paymentReference: string;
  declaredDate: string;
  paidDate: string;
}

export interface TrackingCompany {
  companyId: string;
  companyName: string;
  currency: string;
  requests: number;
  paidAmount: number;
  pendingAmount: number;
  lateAmount: number;
  lateCount: number;
  maxDaysLate: number;
  lastPaidDate: string;
}

export type TrackingFilter = 'all' | 'paid' | 'pending' | 'late' | 'cancelled';

/** Nombre de jours entre deux dates AAAA-MM-JJ (b - a). */
export function daysBetween(a: string, b: string): number {
  return Math.round((Date.parse(`${b}T00:00:00Z`) - Date.parse(`${a}T00:00:00Z`)) / 86_400_000);
}

/** Retard d'une demande : payée après l'échéance, ou échéance dépassée sans paiement. */
export function remittanceLateness(r: Pick<TrackingRemittance, 'status' | 'dueDate' | 'paidDate'>, today: string): number {
  if (r.status === 'cancelled' || !r.dueDate) return 0;
  const end = r.status === 'paid' ? (r.paidDate || today) : today;
  return Math.max(0, daysBetween(r.dueDate, end));
}

/** Référence courte lisible d'une demande (6 derniers caractères). */
export function remittanceReference(id: string): string {
  return id.slice(-6).toUpperCase();
}

function orderLabel(n: string | number | null): string {
  if (n === null || n === undefined || n === '') return '';
  return typeof n === 'number' ? String(n).padStart(3, '0') : n;
}

/**
 * Lignes du suivi : une par demande et par établissement, avec tous les
 * numéros de commande de ce versement ; synthèse par entreprise et devise.
 */
export function remittanceTracking(
  remittances: TrackingRemittance[], entries: TrackingEntry[], today: string, filter: TrackingFilter = 'all',
): { rows: TrackingRow[]; companies: TrackingCompany[] } {
  const byRemittance = new Map<string, TrackingEntry[]>();
  for (const e of entries) {
    const list = byRemittance.get(e.remittanceId) ?? [];
    list.push(e);
    byRemittance.set(e.remittanceId, list);
  }
  const keep = (r: TrackingRemittance, late: number) => {
    switch (filter) {
      case 'paid': return r.status === 'paid';
      case 'pending': return r.status === 'requested' || r.status === 'declared';
      case 'late': return r.status !== 'cancelled' && r.status !== 'paid' && late > 0;
      case 'cancelled': return r.status === 'cancelled';
      default: return true;
    }
  };

  const rows: TrackingRow[] = [];
  const companies = new Map<string, TrackingCompany>();
  const sorted = [...remittances].sort((a, b) =>
    b.requestedDate.localeCompare(a.requestedDate) || a.companyName.localeCompare(b.companyName));
  for (const r of sorted) {
    const late = remittanceLateness(r, today);
    const open = r.status === 'requested' || r.status === 'declared';
    if (r.status !== 'cancelled') {
      const key = `${r.companyId}|${r.currency}`;
      const c = companies.get(key) ?? {
        companyId: r.companyId, companyName: r.companyName, currency: r.currency, requests: 0,
        paidAmount: 0, pendingAmount: 0, lateAmount: 0, lateCount: 0, maxDaysLate: 0, lastPaidDate: '',
      };
      c.requests++;
      if (r.status === 'paid') {
        c.paidAmount += r.amount;
        if ((r.paidDate ?? '') > c.lastPaidDate) c.lastPaidDate = r.paidDate ?? '';
      }
      if (open) c.pendingAmount += r.amount;
      if (open && late > 0) { c.lateAmount += r.amount; c.lateCount++; }
      if (late > c.maxDaysLate) c.maxDaysLate = late;
      companies.set(key, c);
    }
    if (!keep(r, late)) continue;

    // Part de chaque établissement dans la demande.
    const parts = new Map<string, { name: string; amount: number; orders: string[] }>();
    for (const e of byRemittance.get(r.id) ?? []) {
      const p = parts.get(e.restaurantId) ?? { name: e.restaurantName, amount: 0, orders: [] };
      p.amount += e.amount;
      const label = orderLabel(e.orderNumber);
      if (label && !p.orders.includes(label)) p.orders.push(label);
      parts.set(e.restaurantId, p);
    }
    if (parts.size === 0) parts.set('', { name: '', amount: r.amount, orders: [] });
    const reference = r.status === 'paid'
      ? (r.paidReference || r.declaredReference || '')
      : (r.declaredReference || '');
    const method = r.status === 'paid' ? (r.paidMethod || r.declaredMethod || '') : (r.declaredMethod || '');
    for (const [restaurantId, p] of [...parts.entries()].sort((a, b) => a[1].name.localeCompare(b[1].name))) {
      rows.push({
        remittanceId: r.id,
        reference: remittanceReference(r.id),
        companyId: r.companyId,
        companyName: r.companyName,
        restaurantId,
        restaurantName: p.name,
        currency: r.currency,
        amount: p.amount,
        orders: p.orders.sort(),
        period: r.periodFrom === r.periodTo ? r.periodFrom : `${r.periodFrom} - ${r.periodTo}`,
        requestedDate: r.requestedDate,
        dueDate: r.dueDate,
        status: r.status,
        late: late > 0,
        daysLate: late,
        method,
        paymentReference: reference,
        declaredDate: r.declaredDate ?? '',
        paidDate: r.paidDate ?? '',
      });
    }
  }
  return {
    rows,
    companies: [...companies.values()].sort((a, b) =>
      b.lateAmount - a.lateAmount || a.companyName.localeCompare(b.companyName)),
  };
}
