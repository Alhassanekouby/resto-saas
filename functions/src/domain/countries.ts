/**
 * Paramètres par pays. Les taux sont exprimés en points de base
 * (1800 = 18 %) pour rester en nombres entiers.
 *
 * ⚠️ À faire valider par un expert-comptable local avant commercialisation.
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
}

export const COUNTRIES: Record<string, CountryConfig> = {
  // Pays pilote : Guinée (franc guinéen, hors zone UEMOA).
  GN: {
    code: 'GN',
    name: 'Guinée',
    currency: 'GNF',
    currencyDecimals: 0,
    defaultTimezone: 'Africa/Conakry',
    vatRates: [
      // Taux normal unique ; pas de taux réduit pour la restauration.
      { code: 'normal', label: 'TVA 18 %', basisPoints: 1800 },
      // Entreprises sous le seuil de franchise de TVA (1 milliard GNF de CA).
      { code: 'exempt', label: 'Non assujetti (franchise de TVA)', basisPoints: 0 },
    ],
    taxIdLabel: 'NIF',
    taxIdPattern: /^[0-9A-Z][0-9A-Z\-/ ]{4,24}$/i,
  },
  // Deuxième pays : Sénégal (franc CFA BCEAO).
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
  },
};

export function getCountry(code: string): CountryConfig {
  const country = COUNTRIES[code];
  if (!country) {
    throw new Error(`Pays non pris en charge : ${code}`);
  }
  return country;
}
