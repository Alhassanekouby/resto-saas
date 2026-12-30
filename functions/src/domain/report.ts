/**
 * R1 — Extraction du tableau de bord (Excel, PDF) : mêmes totaux que l'écran,
 * additionnés jour par jour à partir des documents daily_stats.
 */
import { METHOD_LABELS } from './paymentCatalog';
import { Language } from '../i18n/translate';

type Num = Record<string, unknown>;
const int = (v: unknown): number => (typeof v === 'number' && Number.isFinite(v) ? Math.round(v) : 0);

export interface DayRow {
  date: string;
  revenue: number;
  ordersCount: number;
  paidOrders: number;
  vatCollected: number;
  refundsTotal: number;
  cancelledCount: number;
}

export interface CashRow {
  date: string;
  closed: boolean;
  openingFloat: number;
  expectedCash: number | null;
  countedCash: number | null;
  difference: number | null;
}

export interface Report {
  companyName: string;
  restaurantName: string;
  currency: string;
  from: string;
  to: string;
  generatedAt: string;
  kpis: {
    revenue: number;
    ordersCount: number;
    averageBasket: number;
    vatCollected: number;
    refundsTotal: number;
    cancelledCount: number;
    /** Pourboires : hors chiffre d'affaires et hors TVA. */
    tipsTotal: number;
    /** Commissions de la plateforme perçues : dues à l'éditeur, hors CA. */
    platformFeesTotal: number;
  };
  days: DayRow[];
  methods: { code: string; amount: number }[];
  channels: { code: string; count: number }[];
  products: { name: string; quantity: number; amount: number }[];
  cash: CashRow[];
}

/** Tous les jours de la période, bornes comprises (AAAA-MM-JJ). */
export function daysBetween(from: string, to: string): string[] {
  const out: string[] = [];
  const d = new Date(`${from}T00:00:00Z`);
  const end = new Date(`${to}T00:00:00Z`);
  while (d <= end) {
    out.push(d.toISOString().slice(0, 10));
    d.setUTCDate(d.getUTCDate() + 1);
  }
  return out;
}

export function buildReport(params: {
  companyName: string;
  restaurantName: string;
  currency: string;
  from: string;
  to: string;
  generatedAt: string;
  stats: Num[];
  sessions: Num[];
}): Report {
  const byDate = new Map<string, Num>();
  for (const s of params.stats) byDate.set(String(s.date), s);

  let revenue = 0, ordersCount = 0, paidOrders = 0, paidOrdersTotal = 0;
  let vatCollected = 0, refundsTotal = 0, cancelledCount = 0, tipsTotal = 0, platformFeesTotal = 0;
  const methods = new Map<string, number>();
  const channels = new Map<string, number>();
  const products = new Map<string, { name: string; quantity: number; amount: number }>();
  const addMap = (into: Map<string, number>, from: unknown) => {
    if (from && typeof from === 'object') {
      for (const [k, v] of Object.entries(from as Num)) into.set(k, (into.get(k) ?? 0) + int(v));
    }
  };

  const days: DayRow[] = daysBetween(params.from, params.to).map((date) => {
    const s = byDate.get(date) ?? {};
    revenue += int(s.revenue);
    ordersCount += int(s.ordersCount);
    paidOrders += int(s.paidOrders);
    paidOrdersTotal += int(s.paidOrdersTotal);
    vatCollected += int(s.vatCollected);
    refundsTotal += int(s.refundsTotal);
    cancelledCount += int(s.cancelledCount);
    tipsTotal += int(s.tipsTotal);
    platformFeesTotal += int(s.platformFeesTotal);
    addMap(methods, s.byMethod);
    addMap(channels, s.byChannel);
    if (s.products && typeof s.products === 'object') {
      for (const [id, v] of Object.entries(s.products as Record<string, Num>)) {
        const prev = products.get(id) ?? { name: String(v?.name ?? id), quantity: 0, amount: 0 };
        products.set(id, {
          name: String(v?.name ?? prev.name),
          quantity: prev.quantity + int(v?.quantity),
          amount: prev.amount + int(v?.amount),
        });
      }
    }
    return {
      date,
      revenue: int(s.revenue),
      ordersCount: int(s.ordersCount),
      paidOrders: int(s.paidOrders),
      vatCollected: int(s.vatCollected),
      refundsTotal: int(s.refundsTotal),
      cancelledCount: int(s.cancelledCount),
    };
  });

  const cash: CashRow[] = params.sessions
    .map((x) => {
      const closed = x.status === 'closed';
      const report = (x.report ?? {}) as Num;
      return {
        date: String(x.businessDate ?? ''),
        closed,
        openingFloat: int(x.openingFloat),
        expectedCash: closed ? int(report.expectedCash) : null,
        countedCash: closed ? int(x.countedCash) : null,
        difference: closed ? int(x.difference) : null,
      };
    })
    .sort((a, b) => a.date.localeCompare(b.date));

  return {
    companyName: params.companyName,
    restaurantName: params.restaurantName,
    currency: params.currency,
    from: params.from,
    to: params.to,
    generatedAt: params.generatedAt,
    kpis: {
      revenue,
      ordersCount,
      averageBasket: paidOrders === 0 ? 0 : Math.round(paidOrdersTotal / paidOrders),
      vatCollected,
      refundsTotal,
      cancelledCount,
      tipsTotal,
      platformFeesTotal,
    },
    days,
    methods: [...methods].map(([code, amount]) => ({ code, amount })).sort((a, b) => b.amount - a.amount),
    channels: [...channels].map(([code, count]) => ({ code, count })).sort((a, b) => b.count - a.count),
    products: [...products.values()].sort((a, b) => b.amount - a.amount),
    cash,
  };
}

/** Montant lisible : « 45 000 GNF » (espaces simples, lisibles partout). */
export function money(amount: number, currency: string): string {
  const digits = Math.abs(amount).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ' ');
  return `${amount < 0 ? '-' : ''}${digits} ${currency}`;
}

// ---------------------------------------------------------------------------
// Libellés des fichiers, dans la langue de l'utilisateur.
// ---------------------------------------------------------------------------
const L = {
  title: ['Tableau de bord', 'Dashboard', 'Panel de control', 'Painel de controlo'],
  company: ['Entreprise', 'Company', 'Empresa', 'Empresa'],
  restaurant: ['Établissement', 'Restaurant', 'Establecimiento', 'Estabelecimento'],
  period: ['Période', 'Period', 'Periodo', 'Período'],
  periodValue: ['du {0} au {1}', 'from {0} to {1}', 'del {0} al {1}', 'de {0} a {1}'],
  generated: ['Extrait le', 'Exported on', 'Extraído el', 'Extraído em'],
  currency: ['Devise', 'Currency', 'Moneda', 'Moeda'],
  summary: ['Synthèse', 'Summary', 'Resumen', 'Resumo'],
  indicator: ['Indicateur', 'Indicator', 'Indicador', 'Indicador'],
  value: ['Valeur', 'Value', 'Valor', 'Valor'],
  revenue: ["Chiffre d'affaires net", 'Net revenue', 'Facturación neta', 'Volume de negócios líquido'],
  orders: ['Commandes', 'Orders', 'Pedidos', 'Pedidos'],
  paidOrders: ['Commandes soldées', 'Paid orders', 'Pedidos pagados', 'Pedidos pagos'],
  basket: ['Panier moyen', 'Average basket', 'Ticket medio', 'Talão médio'],
  vat: ['TVA collectée', 'VAT collected', 'IVA recaudado', 'IVA cobrado'],
  refunds: ['Remboursements', 'Refunds', 'Reembolsos', 'Reembolsos'],
  cancellations: ['Annulations', 'Cancellations', 'Cancelaciones', 'Cancelamentos'],
  platformFees: ['Commissions plateforme (dues à l\'éditeur)', 'Platform fees (owed to the provider)', 'Comisiones de la plataforma (debidas al editor)', 'Comissões da plataforma (devidas ao editor)'],
  tips: ['Pourboires (hors CA)', 'Tips (not in revenue)', 'Propinas (fuera de facturación)', 'Gorjetas (fora do volume de negócios)'],
  byDay: ['Par jour', 'By day', 'Por día', 'Por dia'],
  date: ['Date', 'Date', 'Fecha', 'Data'],
  byMethod: ['Moyens de paiement', 'Payment methods', 'Medios de pago', 'Meios de pagamento'],
  method: ['Moyen', 'Method', 'Medio', 'Meio'],
  amount: ['Montant', 'Amount', 'Importe', 'Montante'],
  byChannel: ['Canaux', 'Channels', 'Canales', 'Canais'],
  channel: ['Canal', 'Channel', 'Canal', 'Canal'],
  count: ['Nombre', 'Count', 'Número', 'Número'],
  products: ['Produits vendus', 'Products sold', 'Productos vendidos', 'Produtos vendidos'],
  product: ['Produit', 'Product', 'Producto', 'Produto'],
  quantity: ['Quantité', 'Quantity', 'Cantidad', 'Quantidade'],
  cash: ['Sessions de caisse', 'Cash sessions', 'Sesiones de caja', 'Sessões de caixa'],
  status: ['Statut', 'Status', 'Estado', 'Estado'],
  closed: ['Clôturée', 'Closed', 'Cerrada', 'Fechada'],
  open: ['Ouverte', 'Open', 'Abierta', 'Aberta'],
  float: ['Fond de caisse', 'Opening float', 'Fondo de caja', 'Fundo de caixa'],
  expected: ['Attendu', 'Expected', 'Esperado', 'Esperado'],
  counted: ['Compté', 'Counted', 'Contado', 'Contado'],
  difference: ['Écart', 'Difference', 'Diferencia', 'Diferença'],
  none: ['Aucune donnée sur la période.', 'No data for this period.', 'Sin datos en el periodo.', 'Sem dados no período.'],
  page: ['Page {0} / {1}', 'Page {0} / {1}', 'Página {0} / {1}', 'Página {0} / {1}'],
  cashMethod: ['Espèces', 'Cash', 'Efectivo', 'Numerário'],
  qr: ['QR code', 'QR code', 'Código QR', 'Código QR'],
  waiter: ['Serveur', 'Waiter', 'Camarero', 'Empregado de mesa'],
  kiosk: ['Borne', 'Kiosk', 'Quiosco', 'Quiosque'],
} as const;

export type LabelKey = keyof typeof L;
const IDX: Record<Language, number> = { fr: 0, en: 1, es: 2, pt: 3 };

export function label(lang: Language, key: LabelKey, args: (string | number)[] = []): string {
  let s: string = L[key][IDX[lang]];
  args.forEach((a, i) => { s = s.replace(`{${i}}`, String(a)); });
  return s;
}

export function methodLabel(lang: Language, code: string): string {
  if (code === 'cash') return label(lang, 'cashMethod');
  if (code === 'card') return ({ fr: 'Carte bancaire', en: 'Bank card', es: 'Tarjeta bancaria', pt: 'Cartão bancário' } as Record<string, string>)[lang] ?? 'Carte bancaire';
  return (METHOD_LABELS as Record<string, string>)[code] ?? code;
}

export function channelLabel(lang: Language, code: string): string {
  return code === 'qr' || code === 'waiter' || code === 'kiosk' ? label(lang, code) : code;
}

/** Nom de fichier sûr : tableau-de-bord_<établissement>_<du>_<au>.xlsx */
export function exportFileName(restaurantName: string, from: string, to: string, ext: string): string {
  const slug = restaurantName
    .normalize('NFD').replace(/[\u0300-\u036f]/g, '')
    .replace(/[^A-Za-z0-9]+/g, '-').replace(/^-|-$/g, '').toLowerCase() || 'etablissement';
  return `tableau-de-bord_${slug}_${from}_${to}.${ext}`;
}
