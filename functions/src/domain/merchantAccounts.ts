/**
 * Comptes marchands des restaurants : chaque établissement raccorde SON
 * compte Orange Money, Wave ou MTN MoMo depuis le back-office. L'argent des
 * clients arrive directement sur le compte du restaurant (qui reverse
 * ensuite la commission de la plateforme, comme pour les espèces).
 *
 * Les clés sont chiffrées (AES-256-GCM) et ne sont jamais renvoyées aux
 * écrans : seules leurs 4 dernières lettres sont affichées.
 */
import { ElectronicMethod } from './paymentCatalog';

export type DirectProvider = 'orange_money' | 'wave' | 'mtn_momo';
export const DIRECT_PROVIDERS: DirectProvider[] = ['orange_money', 'wave', 'mtn_momo'];

export interface AccountField {
  key: string;
  label: string;
  secret: boolean;
  required: boolean;
  help: string;
}

export interface DirectProviderDef {
  id: DirectProvider;
  name: string;
  method: ElectronicMethod;
  /** Pays où l'API marchand directe existe (à confirmer avec l'opérateur). */
  countries: string[];
  /** Où le restaurant obtient ses accès. */
  portal: string;
  fields: AccountField[];
}

export const DIRECT_PROVIDER_DEFS: Record<DirectProvider, DirectProviderDef> = {
  orange_money: {
    id: 'orange_money',
    name: 'Orange Money',
    method: 'orange_money',
    countries: ['BF', 'CI', 'GN', 'GW', 'LR', 'ML', 'SN', 'SL'],
    portal: 'https://developer.orange.com (API « Orange Money Web Payment / M Payment »)',
    fields: [
      { key: 'clientId', label: 'Client ID', secret: false, required: true, help: 'Application Orange Developer' },
      { key: 'clientSecret', label: 'Client secret', secret: true, required: true, help: 'Application Orange Developer' },
      { key: 'merchantKey', label: 'Merchant key', secret: true, required: true, help: 'Clé marchand fournie par Orange Money' },
    ],
  },
  wave: {
    id: 'wave',
    name: 'Wave',
    method: 'wave',
    countries: ['BF', 'CI', 'GM', 'ML', 'SN'],
    portal: 'https://business.wave.com (Développeurs → Clés API)',
    fields: [
      { key: 'apiKey', label: 'Clé API (Checkout)', secret: true, required: true, help: 'Portail Wave Business, permission « Checkout »' },
      { key: 'webhookSecret', label: 'Secret du webhook', secret: true, required: true, help: 'Affiché à la création du webhook' },
    ],
  },
  mtn_momo: {
    id: 'mtn_momo',
    name: 'MTN MoMo',
    method: 'mtn_momo',
    countries: ['BJ', 'CI', 'GH', 'GN', 'GW', 'LR', 'NG'],
    portal: 'https://momodeveloper.mtn.com (produit « Collection »)',
    fields: [
      { key: 'subscriptionKey', label: 'Clé d\'abonnement (Primary key)', secret: true, required: true, help: 'Produit Collection' },
      { key: 'apiUser', label: 'API user', secret: false, required: true, help: 'Identifiant fourni par MTN' },
      { key: 'apiKey', label: 'API key', secret: true, required: true, help: 'Clé fournie par MTN' },
      { key: 'targetEnvironment', label: 'Environnement (X-Target-Environment)', secret: false, required: true,
        help: '« sandbox » en test ; en production, la valeur donnée par MTN pour votre pays' },
    ],
  },
};

export type AccountMode = 'sandbox' | 'live';

/** Opérateurs raccordables dans le pays d'un établissement. */
export function directProvidersFor(country: string | null | undefined): DirectProviderDef[] {
  if (!country) return [];
  return DIRECT_PROVIDERS.map((p) => DIRECT_PROVIDER_DEFS[p]).filter((d) => d.countries.includes(country));
}

export const providerForMethod = (method: string): DirectProvider | null =>
  (DIRECT_PROVIDERS as string[]).includes(method) ? method as DirectProvider : null;

/** Champs obligatoires manquants ou mal formés. */
export function accountFieldsProblem(provider: DirectProvider, fields: Record<string, string>): string | null {
  for (const f of DIRECT_PROVIDER_DEFS[provider].fields) {
    const v = (fields[f.key] ?? '').trim();
    if (f.required && !v) return `Champ obligatoire : ${f.label}.`;
    if (v.length > 500) return `Valeur trop longue : ${f.label}.`;
  }
  return null;
}

/** Version affichable : secrets masqués (4 derniers caractères). */
export function maskFields(provider: DirectProvider, fields: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const f of DIRECT_PROVIDER_DEFS[provider].fields) {
    const v = (fields[f.key] ?? '').trim();
    out[f.key] = !v ? '' : f.secret ? `••••${v.slice(-4)}` : v;
  }
  return out;
}

/**
 * Mise à jour : un champ secret laissé vide garde l'ancienne valeur
 * (l'écran ne connaît jamais la valeur d'origine).
 */
export function mergeFields(provider: DirectProvider, previous: Record<string, string>, incoming: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const f of DIRECT_PROVIDER_DEFS[provider].fields) {
    const v = (incoming[f.key] ?? '').trim();
    out[f.key] = v || (previous[f.key] ?? '');
  }
  return out;
}

/** Numéro international sans « + » ni espaces (format MSISDN). */
export function msisdn(phone: string): string {
  return phone.replace(/[^\d]/g, '');
}
