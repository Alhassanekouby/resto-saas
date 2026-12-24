/**
 * $4 — Annulations et remboursements (scénarios 19, 20 et 23).
 */
import { Role } from './roles';

const MANAGERS: Role[] = ['company_admin', 'owner', 'manager'];
const FRONT: Role[] = ['server', 'cashier'];

export type Decision = { allowed: true } | { allowed: false; reason: string };

/**
 * Scénario 19 — Un serveur ou un caissier peut annuler une commande tant
 * qu'elle n'est pas partie en cuisine ; ensuite, il faut un responsable.
 * Une commande remise au client ou déjà annulée ne s'annule plus.
 */
export function canCancelOrder(role: Role, status: string, netPaid: number): Decision {
  if (status === 'served' || status === 'cancelled') {
    return { allowed: false, reason: 'Cette commande ne peut plus être annulée.' };
  }
  if (netPaid > 0) {
    return { allowed: false, reason: 'Commande déjà encaissée : remboursez d\'abord le client.' };
  }
  if (MANAGERS.includes(role)) return { allowed: true };
  if (FRONT.includes(role) && status === 'new') return { allowed: true };
  if (FRONT.includes(role)) {
    return { allowed: false, reason: 'Commande en préparation : un responsable doit l\'annuler.' };
  }
  return { allowed: false, reason: 'Votre rôle ne permet pas d\'annuler une commande.' };
}

/** Scénario 23 — Seul un responsable rembourse. */
export function canRefund(role: Role): Decision {
  return MANAGERS.includes(role)
    ? { allowed: true }
    : { allowed: false, reason: 'Seul un responsable peut effectuer un remboursement.' };
}

/** Rôles qui encaissent et tiennent la caisse. */
export const CASH_ROLES = ['company_admin', 'owner', 'manager', 'cashier'] as const;
