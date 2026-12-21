/**
 * Rôles du MVP (cahier des charges, § 4).
 * Les autres rôles (directeur, réceptionniste, livreur, acheteur...)
 * seront ajoutés avec leurs modules.
 */
export const ROLES = [
  'super_admin',
  'company_admin',
  'owner',
  'manager',
  'server',
  'cook',
  'cashier',
] as const;

export type Role = (typeof ROLES)[number];

/** Rôles rattachés à une entreprise (tous sauf l'éditeur). */
export const COMPANY_ROLES = [
  'company_admin',
  'owner',
  'manager',
  'server',
  'cook',
  'cashier',
] as const satisfies readonly Exclude<Role, 'super_admin'>[];
export type CompanyRole = (typeof COMPANY_ROLES)[number];

/** Rôles qui voient tous les établissements de leur entreprise. */
export const ALL_RESTAURANTS_ROLES: readonly CompanyRole[] = ['company_admin', 'owner'];

/** Contenu des custom claims portés par le jeton Firebase. */
export interface UserClaims {
  role: Role;
  companyId?: string;
  restaurantIds?: string[];
}
