import { ALL_RESTAURANTS_ROLES, CompanyRole, UserClaims } from './roles';

/**
 * Qui peut inviter qui.
 *  - company_admin : tous les rôles de l'entreprise
 *  - owner         : tous sauf company_admin
 *  - manager       : uniquement le personnel de service, dans SES établissements
 */
const INVITABLE_BY: Record<string, readonly CompanyRole[]> = {
  company_admin: ['company_admin', 'owner', 'manager', 'server', 'cook', 'cashier'],
  owner: ['owner', 'manager', 'server', 'cook', 'cashier'],
  manager: ['server', 'cook', 'cashier'],
};

export type Decision = { allowed: true } | { allowed: false; reason: string };

const deny = (reason: string): Decision => ({ allowed: false, reason });
const allow: Decision = { allowed: true };

export function canCreateCompany(caller: UserClaims | undefined): Decision {
  if (caller?.role !== 'super_admin') {
    return deny('Seul le super administrateur peut créer une entreprise.');
  }
  return allow;
}

export function canCreateRestaurant(caller: UserClaims | undefined, companyId: string): Decision {
  if (!caller || caller.companyId !== companyId) {
    return deny('Vous n\'appartenez pas à cette entreprise.');
  }
  if (!ALL_RESTAURANTS_ROLES.includes(caller.role as CompanyRole)) {
    return deny('Seuls l\'administrateur et le propriétaire peuvent créer un établissement.');
  }
  return allow;
}

export function canInviteEmployee(
  caller: UserClaims | undefined,
  companyId: string,
  targetRole: CompanyRole,
  targetRestaurantIds: string[],
): Decision {
  if (!caller || caller.companyId !== companyId) {
    return deny('Vous n\'appartenez pas à cette entreprise.');
  }
  const allowedRoles = INVITABLE_BY[caller.role];
  if (!allowedRoles) {
    return deny('Votre rôle ne permet pas d\'inviter des employés.');
  }
  if (!allowedRoles.includes(targetRole)) {
    return deny(`Votre rôle ne permet pas d'attribuer le rôle « ${targetRole} ».`);
  }
  const needsRestaurants = !ALL_RESTAURANTS_ROLES.includes(targetRole);
  if (needsRestaurants && targetRestaurantIds.length === 0) {
    return deny('Ce rôle doit être rattaché à au moins un établissement.');
  }
  if (caller.role === 'manager') {
    const own = new Set(caller.restaurantIds ?? []);
    const outside = targetRestaurantIds.filter((id) => !own.has(id));
    if (outside.length > 0) {
      return deny('Un gérant ne peut affecter que ses propres établissements.');
    }
  }
  return allow;
}

/** Claims à poser sur le compte de l'employé invité. */
export function claimsForEmployee(
  companyId: string,
  role: CompanyRole,
  restaurantIds: string[],
): UserClaims {
  return ALL_RESTAURANTS_ROLES.includes(role)
    ? { role, companyId, restaurantIds: [] }
    : { role, companyId, restaurantIds: [...new Set(restaurantIds)] };
}

/** L'utilisateur peut-il agir dans cet établissement avec l'un de ces rôles ? */
export function canActInRestaurant(
  caller: UserClaims | undefined,
  companyId: string,
  restaurantId: string,
  roles: readonly string[],
): Decision {
  if (!caller || caller.companyId !== companyId) {
    return deny('Vous n\'appartenez pas à cette entreprise.');
  }
  if (!roles.includes(caller.role)) {
    return deny('Votre rôle ne permet pas cette action.');
  }
  const allRestaurants = ALL_RESTAURANTS_ROLES.includes(caller.role as CompanyRole);
  if (!allRestaurants && !(caller.restaurantIds ?? []).includes(restaurantId)) {
    return deny('Vous n\'avez pas accès à cet établissement.');
  }
  return allow;
}

/** R1 — Tableau de bord et ses extractions : direction et gérant de l'établissement. */
export function canViewDashboard(
  caller: UserClaims | undefined,
  companyId: string,
  restaurantId: string,
): Decision {
  if (!caller || caller.companyId !== companyId) {
    return deny('Vous n\'appartenez pas à cette entreprise.');
  }
  if (ALL_RESTAURANTS_ROLES.includes(caller.role as CompanyRole)) return allow;
  if (caller.role === 'manager' && (caller.restaurantIds ?? []).includes(restaurantId)) return allow;
  return deny('Seuls la direction et le gérant de l\'établissement voient le tableau de bord.');
}

/** Fidélité — coupons, réglages du parrainage, blocage d'un client : la direction. */
export function canManageLoyalty(caller: UserClaims | undefined, companyId: string): Decision {
  if (!caller || caller.companyId !== companyId) {
    return deny('Vous n\'appartenez pas à cette entreprise.');
  }
  if (ALL_RESTAURANTS_ROLES.includes(caller.role as CompanyRole)) return allow;
  return deny('Seuls l\'administrateur et le propriétaire gèrent les coupons et les clients.');
}
