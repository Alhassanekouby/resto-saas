/**
 * Identifiants et mots de passe gérés par un responsable.
 *
 * - Super administrateur : tous les comptes des entreprises clientes.
 * - Administrateur d'entreprise : tous les comptes de son entreprise.
 * - Propriétaire : son entreprise, sauf les administrateurs.
 * - Gérant : serveurs, cuisiniers et caissiers de SES établissements.
 *
 * Un employé sans e-mail se connecte avec un identifiant (ex. « awa.cuisine ») :
 * il est enregistré sous une adresse technique jamais utilisée pour écrire.
 */
import { CompanyRole, UserClaims } from './roles';
import { Decision } from './permissions';

export const USERNAME_DOMAIN = 'identifiant.restosaas.invalid';
export const USERNAME_PATTERN = /^[a-z0-9][a-z0-9._-]{2,29}$/;

export const usernameToEmail = (username: string) => `${username.trim().toLowerCase()}@${USERNAME_DOMAIN}`;
export const isUsernameEmail = (email: string | null | undefined) => Boolean(email?.endsWith(`@${USERNAME_DOMAIN}`));
export const emailToUsername = (email: string) => email.split('@')[0];

/** Mot de passe : 8 caractères minimum, au moins une lettre et un chiffre. */
export function passwordProblem(password: string): string | null {
  if (password.length < 8) return 'Le mot de passe doit contenir au moins 8 caractères.';
  if (password.length > 128) return 'Mot de passe trop long.';
  if (!/[A-Za-zÀ-ÿ]/.test(password) || !/\d/.test(password)) {
    return 'Le mot de passe doit contenir au moins une lettre et un chiffre.';
  }
  return null;
}

const MANAGER_MANAGES: readonly CompanyRole[] = ['server', 'cook', 'cashier'];

export function canManageCredentials(
  caller: UserClaims | undefined,
  target: { uid: string; role?: string; companyId?: string; restaurantIds?: string[] },
  callerUid: string,
): Decision {
  const deny = (reason: string): Decision => ({ allowed: false, reason });
  if (!caller) return deny('Session expirée, reconnectez-vous.');
  if (target.role === 'super_admin') return deny('Ce compte éditeur ne peut pas être modifié ici.');
  if (caller.role === 'super_admin') {
    return target.companyId ? { allowed: true } : deny('Ce compte n\'appartient à aucune entreprise.');
  }
  if (!caller.companyId || caller.companyId !== target.companyId) {
    return deny('Ce compte n\'appartient pas à votre entreprise.');
  }
  if (target.uid === callerUid) {
    return deny('Pour votre propre compte, utilisez « Changer mon mot de passe ».');
  }
  switch (caller.role) {
    case 'company_admin':
      return { allowed: true };
    case 'owner':
      return target.role === 'company_admin'
        ? deny('Seul un administrateur peut modifier un autre administrateur.')
        : { allowed: true };
    case 'manager': {
      if (!MANAGER_MANAGES.includes(target.role as CompanyRole)) {
        return deny('Un gérant ne gère que les serveurs, cuisiniers et caissiers.');
      }
      const own = new Set(caller.restaurantIds ?? []);
      return (target.restaurantIds ?? []).some((r) => own.has(r))
        ? { allowed: true }
        : deny('Cet employé ne travaille pas dans vos établissements.');
    }
    default:
      return deny('Votre rôle ne permet pas de gérer les identifiants.');
  }
}
