/**
 * Super administrateur : suspendre, réactiver, résilier l'abonnement ou
 * supprimer le compte d'une entreprise cliente.
 *
 *  - suspendre  : accès coupé (personnel déconnecté, menus et bornes fermés),
 *                 l'abonnement reprend tel quel à la réactivation ;
 *  - résilier   : fin de l'abonnement, accès coupé ; une réactivation
 *                 repart sur un abonnement actif ;
 *  - supprimer  : comptes du personnel et photos effacés, définitif.
 *                 Les pièces comptables (commandes, paiements, tickets,
 *                 statistiques, journal d'audit) sont conservées : obligation
 *                 légale de conservation (10 ans, droit comptable OHADA).
 */

export const COMPANY_ACTIONS = ['suspend', 'reactivate', 'cancel', 'delete'] as const;
export type CompanyAction = (typeof COMPANY_ACTIONS)[number];

export interface CompanyState {
  status: string;
  subscriptionStatus: string;
  previousSubscriptionStatus?: string | null;
}

export type AccessEffect = 'block' | 'restore' | 'erase';

export type LifecyclePlan =
  | { allowed: true; next: Required<CompanyState>; access: AccessEffect; auditAction: string }
  | { allowed: false; reason: string };

const deny = (reason: string): LifecyclePlan => ({ allowed: false, reason });

export function planCompanyAction(state: CompanyState, action: CompanyAction): LifecyclePlan {
  if (state.status === 'deleted') return deny('Ce compte a été supprimé.');

  switch (action) {
    case 'suspend':
      if (state.status !== 'active') return deny('Ce compte est déjà suspendu.');
      return {
        allowed: true,
        access: 'block',
        auditAction: 'company.suspended',
        next: {
          status: 'suspended',
          subscriptionStatus: 'suspended',
          previousSubscriptionStatus: state.subscriptionStatus,
        },
      };
    case 'reactivate':
      if (state.status === 'active') return deny('Ce compte est déjà actif.');
      return {
        allowed: true,
        access: 'restore',
        auditAction: 'company.reactivated',
        next: {
          status: 'active',
          subscriptionStatus:
            state.subscriptionStatus === 'cancelled'
              ? 'active'
              : state.previousSubscriptionStatus || 'active',
          previousSubscriptionStatus: null,
        },
      };
    case 'cancel':
      if (state.subscriptionStatus === 'cancelled') return deny('Cet abonnement est déjà résilié.');
      return {
        allowed: true,
        access: 'block',
        auditAction: 'company.subscription_cancelled',
        next: { status: 'suspended', subscriptionStatus: 'cancelled', previousSubscriptionStatus: null },
      };
    case 'delete':
      return {
        allowed: true,
        access: 'erase',
        auditAction: 'company.deleted',
        next: { status: 'deleted', subscriptionStatus: 'cancelled', previousSubscriptionStatus: null },
      };
  }
}

/** Le nom à retaper pour confirmer une suppression (sans tenir compte de la casse). */
export function deletionConfirmed(commercialName: string, typed: string | undefined): boolean {
  const norm = (s: string) => s.trim().replace(/\s+/g, ' ').toLocaleLowerCase('fr');
  return typed !== undefined && norm(typed) !== '' && norm(typed) === norm(commercialName);
}

/** Découpe une liste en paquets (limites des écritures groupées). */
export function chunks<T>(items: T[], size: number): T[][] {
  const out: T[][] = [];
  for (let i = 0; i < items.length; i += size) out.push(items.slice(i, i + size));
  return out;
}
