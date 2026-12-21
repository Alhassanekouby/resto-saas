/**
 * Paramètres par pays. Les taux sont exprimés en points de base
 * (1800 = 18 %) pour rester en nombres entiers.
 *
 * ⚠️ À faire valider par un expert-comptable avant commercialisation
 * (nouveau CGI du Sénégal adopté le 10/12/2026, portée du taux réduit
 * pour la restauration à confirmer).
 */
export interface CountryConfig {
  code: string;
  name: string;
  currency: string;
  /** Nombre de décimales de la devise (0 pour le franc CFA). */
  currencyDecimals: number;
  defaultTimezone: string;
  vatRates: { code: string; label: string; basisPoints: number }[];
  /** Identifiants légaux exigés sur les factures. */
  legalIds: { key: string; label: string; required: boolean }[];
}

export const COUNTRIES: Record<string, CountryConfig> = {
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
    legalIds: [
      { key: 'ninea', label: 'NINEA', required: true },
      { key: 'rccm', label: 'RCCM', required: true },
    ],
  },
};

export function getCountry(code: string): CountryConfig {
  const country = COUNTRIES[code];
  if (!country) {
    throw new Error(`Pays non pris en charge : ${code}`);
  }
  return country;
}
