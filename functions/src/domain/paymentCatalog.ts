/**
 * Catalogue des moyens de paiement électroniques et des agrégateurs par pays
 * (Afrique de l'Ouest). Sert à proposer, à la caisse et au client, les seuls
 * moyens disponibles dans le pays de l'établissement.
 *
 * Couverture indicative (décembre 2026), à confirmer avec chaque prestataire
 * à la signature du contrat ; la liste se modifie ici sans toucher aux écrans.
 * Les cartes bancaires passent TOUJOURS par la page de paiement hébergée de
 * l'agrégateur (certifié PCI DSS) : aucun numéro de carte ne transite ni
 * n'est stocké sur la plateforme.
 */
export const ELECTRONIC_METHODS = [
  'orange_money', 'mtn_momo', 'moov_money', 'wave', 'free_money', 'airtel_money', 'tmoney', 'afrimoney', 'card',
] as const;
export type ElectronicMethod = (typeof ELECTRONIC_METHODS)[number];

export const METHOD_LABELS: Record<ElectronicMethod, string> = {
  orange_money: 'Orange Money',
  mtn_momo: 'MTN MoMo',
  moov_money: 'Moov Money',
  wave: 'Wave',
  free_money: 'Free Money',
  airtel_money: 'Airtel Money',
  tmoney: 'T-Money',
  afrimoney: 'Afrimoney',
  card: 'Carte bancaire',
};

export const isCard = (m: string) => m === 'card';

/** Portefeuilles mobiles des opérateurs, par pays (raccordement direct possible). */
export const COUNTRY_WALLETS: Record<string, ElectronicMethod[]> = {
  BJ: ['mtn_momo', 'moov_money'],
  BF: ['orange_money', 'moov_money'],
  CV: [],
  CI: ['orange_money', 'mtn_momo', 'moov_money', 'wave'],
  GM: ['wave', 'afrimoney'],
  GH: ['mtn_momo', 'airtel_money'],
  GN: ['orange_money', 'mtn_momo'],
  GW: ['orange_money', 'mtn_momo'],
  LR: ['orange_money', 'mtn_momo'],
  ML: ['orange_money', 'moov_money', 'wave'],
  MR: [],
  NE: ['airtel_money', 'moov_money'],
  NG: ['mtn_momo', 'airtel_money'],
  SN: ['orange_money', 'wave', 'free_money'],
  SL: ['orange_money', 'afrimoney'],
  TG: ['tmoney', 'moov_money'],
};

export interface AggregatorDef {
  id: string;
  name: string;
  website: string;
  /** Pays et moyens couverts. */
  coverage: Record<string, ElectronicMethod[]>;
  /** Variables d'environnement / secrets nécessaires au raccordement. */
  credentials: string[];
}

export const AGGREGATORS: AggregatorDef[] = [
  {
    id: 'cinetpay',
    name: 'CinetPay',
    website: 'https://cinetpay.com',
    coverage: {
      CI: ['orange_money', 'mtn_momo', 'moov_money', 'wave', 'card'],
      SN: ['orange_money', 'wave', 'free_money', 'card'],
      GN: ['orange_money', 'mtn_momo', 'card'],
      ML: ['orange_money', 'moov_money', 'card'],
      BF: ['orange_money', 'moov_money', 'card'],
      BJ: ['mtn_momo', 'moov_money', 'card'],
      TG: ['tmoney', 'moov_money', 'card'],
    },
    credentials: ['CINETPAY_API_KEY', 'CINETPAY_SITE_ID', 'CINETPAY_SECRET_KEY'],
  },
  {
    id: 'fedapay',
    name: 'FedaPay',
    website: 'https://fedapay.com',
    coverage: {
      BJ: ['mtn_momo', 'moov_money', 'card'],
      BF: ['orange_money', 'moov_money', 'card'],
      CI: ['orange_money', 'mtn_momo', 'moov_money', 'wave', 'card'],
      GN: ['orange_money', 'mtn_momo', 'card'],
      ML: ['orange_money', 'moov_money', 'card'],
      NE: ['airtel_money', 'moov_money', 'card'],
      SN: ['orange_money', 'wave', 'free_money', 'card'],
      TG: ['tmoney', 'moov_money', 'card'],
    },
    credentials: ['FEDAPAY_SECRET_KEY', 'FEDAPAY_WEBHOOK_SECRET'],
  },
  {
    id: 'paydunya',
    name: 'PayDunya',
    website: 'https://paydunya.com',
    coverage: {
      SN: ['orange_money', 'wave', 'free_money', 'card'],
      CI: ['orange_money', 'mtn_momo', 'moov_money', 'wave', 'card'],
      BJ: ['mtn_momo', 'moov_money', 'card'],
      BF: ['orange_money', 'moov_money', 'card'],
      ML: ['orange_money', 'moov_money', 'card'],
      TG: ['tmoney', 'moov_money', 'card'],
    },
    credentials: ['PAYDUNYA_MASTER_KEY', 'PAYDUNYA_PRIVATE_KEY', 'PAYDUNYA_TOKEN'],
  },
  {
    id: 'paystack',
    name: 'Paystack',
    website: 'https://paystack.com',
    coverage: {
      NG: ['card'],
      GH: ['mtn_momo', 'airtel_money', 'card'],
      CI: ['orange_money', 'mtn_momo', 'wave', 'card'],
    },
    credentials: ['PAYSTACK_SECRET_KEY'],
  },
  {
    id: 'flutterwave',
    name: 'Flutterwave',
    website: 'https://flutterwave.com',
    coverage: {
      NG: ['card'],
      GH: ['mtn_momo', 'airtel_money', 'card'],
      SN: ['orange_money', 'wave', 'free_money', 'card'],
      CI: ['orange_money', 'mtn_momo', 'moov_money', 'wave', 'card'],
      SL: ['card'],
      LR: ['card'],
      GM: ['card'],
    },
    credentials: ['FLUTTERWAVE_SECRET_KEY', 'FLUTTERWAVE_WEBHOOK_HASH'],
  },
];

export const aggregatorById = (id: string) => AGGREGATORS.find((a) => a.id === id);

/** Moyens électroniques proposables dans un pays (via un agrégateur). */
export function methodsForCountry(country: string | null | undefined): ElectronicMethod[] {
  if (!country) return [];
  const set = new Set<ElectronicMethod>();
  for (const a of AGGREGATORS) for (const m of a.coverage[country] ?? []) set.add(m);
  return ELECTRONIC_METHODS.filter((m) => set.has(m));
}

/** Agrégateurs capables d'encaisser ce moyen dans ce pays. */
export function aggregatorsFor(country: string, method: ElectronicMethod): AggregatorDef[] {
  return AGGREGATORS.filter((a) => (a.coverage[country] ?? []).includes(method));
}

/** Réglage plateforme d'un agrégateur (platform/settings.payments). */
export interface ProviderSetting { enabled: boolean; mode: 'sandbox' | 'live' }

export function providerSettingsFrom(raw: unknown): Record<string, ProviderSetting> {
  const out: Record<string, ProviderSetting> = {};
  const r = (raw ?? {}) as Record<string, { enabled?: unknown; mode?: unknown }>;
  for (const a of AGGREGATORS) {
    const s = r[a.id] ?? {};
    out[a.id] = { enabled: s.enabled === true, mode: s.mode === 'live' ? 'live' : 'sandbox' };
  }
  return out;
}

/**
 * Agrégateur à utiliser : le premier activé par le super administrateur,
 * dont les accès sont configurés, qui couvre ce pays et ce moyen.
 */
export function chooseAggregator(
  country: string, method: ElectronicMethod, settings: Record<string, ProviderSetting>,
  configured: (a: AggregatorDef) => boolean,
): AggregatorDef | null {
  for (const a of aggregatorsFor(country, method)) {
    if (settings[a.id]?.enabled && configured(a)) return a;
  }
  return null;
}
