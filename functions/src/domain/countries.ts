/**
 * Paramètres par pays. Les taux sont exprimés en points de base
 * (1800 = 18 %) pour rester en nombres entiers.
 *
 * Couvre les 16 pays d'Afrique de l'Ouest (CEDEAO + Mauritanie).
 * Taux vérifiés en décembre 2026 ; ils changent régulièrement.
 * ⚠️ À faire valider par un expert-comptable local avant commercialisation.
 * Les montants sont saisis en unités entières de la devise (pas de centimes),
 * y compris pour les devises qui en ont (GHS, NGN, CVE…).
 */
export interface CountryConfig {
  code: string;
  name: string;
  currency: string;
  /** Nombre de décimales de la devise (0 pour GNF et XOF). */
  currencyDecimals: number;
  defaultTimezone: string;
  vatRates: { code: string; label: string; basisPoints: number }[];
  /** Nom local de l'identifiant fiscal de l'entreprise. */
  taxIdLabel: string;
  /** Format accepté pour l'identifiant fiscal (contrôle de forme seulement). */
  taxIdPattern: RegExp;
  /** Registre des sociétés : RCCM dans l'espace OHADA, autre nom ailleurs. */
  registryLabel: string;
  /** Langue officielle utilisée par défaut dans les applications (fr, en, pt). */
  officialLanguage: 'fr' | 'en' | 'es' | 'pt';
  phonePrefix: string;
}

export const COUNTRIES: Record<string, CountryConfig> = {
  // UEMOA
  BJ: {
    code: 'BJ',
    name: 'Bénin',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Porto-Novo',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'IFU',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+229',
  },
  // UEMOA
  BF: {
    code: 'BF',
    name: 'Burkina Faso',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Ouagadougou',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'IFU',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+226',
  },
  CV: {
    code: 'CV',
    name: 'Cap-Vert',
    currency: 'CVE',
    currencyDecimals: 2,
    defaultTimezone: 'Atlantic/Cape_Verde',
    vatRates: [
      { code: 'normal', label: 'IVA 15 %', basisPoints: 1500 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'Registo comercial',
    officialLanguage: 'pt',
    phonePrefix: '+238',
  },
  // UEMOA
  CI: {
    code: 'CI',
    name: 'Côte d\'Ivoire',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Abidjan',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'reduced', label: 'TVA 9 % (taux réduit)', basisPoints: 900 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NCC',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+225',
  },
  GM: {
    code: 'GM',
    name: 'Gambie',
    currency: 'GMD',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Banjul',
    vatRates: [
      { code: 'normal', label: 'VAT 15 %', basisPoints: 1500 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'TIN',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'N° d\'enregistrement',
    officialLanguage: 'en',
    phonePrefix: '+220',
  },
  // Depuis le 1er janvier 2026 (loi 1151) : taux effectif unique de 20 %.
  GH: {
    code: 'GH',
    name: 'Ghana',
    currency: 'GHS',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Accra',
    vatRates: [
      { code: 'normal', label: 'VAT 20 % (15 % + NHIL 2,5 % + GETFund 2,5 %)', basisPoints: 2000 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'TIN',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'N° d\'enregistrement (ORC)',
    officialLanguage: 'en',
    phonePrefix: '+233',
  },
  // Pays pilote.
  GN: {
    code: 'GN',
    name: 'Guinée',
    currency: 'GNF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Conakry',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'exempt', label: 'Non assujetti (franchise de TVA)', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+224',
  },
  // TVA (IVA) en vigueur depuis le 1er janvier 2025.
  GW: {
    code: 'GW',
    name: 'Guinée-Bissau',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Bissau',
    vatRates: [
      { code: 'normal', label: 'IVA 19 %', basisPoints: 1900 },
      { code: 'reduced', label: 'IVA 10 % (taxa reduzida)', basisPoints: 1000 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'pt',
    phonePrefix: '+245',
  },
  // GST 13 % depuis le 1er mai 2026 ; remplacée par une TVA au 1er janvier 2027.
  LR: {
    code: 'LR',
    name: 'Libéria',
    currency: 'LRD',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Monrovia',
    vatRates: [
      { code: 'normal', label: 'GST 13 %', basisPoints: 1300 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'TIN',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'N° d\'enregistrement',
    officialLanguage: 'en',
    phonePrefix: '+231',
  },
  // UEMOA
  ML: {
    code: 'ML',
    name: 'Mali',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Bamako',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+223',
  },
  // Langue officielle : arabe ; l'application utilise le français.
  MR: {
    code: 'MR',
    name: 'Mauritanie',
    currency: 'MRU',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Nouakchott',
    vatRates: [
      { code: 'normal', label: 'TVA 16 %', basisPoints: 1600 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RC',
    officialLanguage: 'fr',
    phonePrefix: '+222',
  },
  // UEMOA
  NE: {
    code: 'NE',
    name: 'Niger',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Niamey',
    vatRates: [
      { code: 'normal', label: 'TVA 19 %', basisPoints: 1900 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+227',
  },
  // Nigeria Tax Act 2025, en vigueur depuis le 1er janvier 2026.
  NG: {
    code: 'NG',
    name: 'Nigeria',
    currency: 'NGN',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Lagos',
    vatRates: [
      { code: 'normal', label: 'VAT 7.5 %', basisPoints: 750 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'TIN',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RC (CAC)',
    officialLanguage: 'en',
    phonePrefix: '+234',
  },
  // Deuxième pays.
  SN: {
    code: 'SN',
    name: 'Sénégal',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Dakar',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'reduced', label: 'TVA 10 % (établissement agréé)', basisPoints: 1000 },
      { code: 'exempt', label: 'Exonéré', basisPoints: 0 },
    ],
    taxIdLabel: 'NINEA',
    taxIdPattern: /^[0-9A-Z ]{7,20}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+221',
  },
  SL: {
    code: 'SL',
    name: 'Sierra Leone',
    currency: 'SLE',
    currencyDecimals: 2,
    defaultTimezone: 'Africa/Freetown',
    vatRates: [
      { code: 'normal', label: 'GST 15 %', basisPoints: 1500 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'TIN',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'N° d\'enregistrement',
    officialLanguage: 'en',
    phonePrefix: '+232',
  },
  // UEMOA
  TG: {
    code: 'TG',
    name: 'Togo',
    currency: 'XOF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Lome',
    vatRates: [
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      { code: 'exempt', label: 'Exonéré / non assujetti', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
    registryLabel: 'RCCM',
    officialLanguage: 'fr',
    phonePrefix: '+228',
  },
};

export function getCountry(code: string): CountryConfig {
  const country = COUNTRIES[code];
  if (!country) {
    throw new Error(`Pays non pris en charge : ${code}`);
  }
  return country;
}
