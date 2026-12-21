import { HttpsError } from 'firebase-functions/v2/https';
import { UserRecord } from 'firebase-admin/auth';
import { auth, isEmulator } from './firebase';

/** Retrouve un compte par e-mail ou le crée sans mot de passe. */
export async function getOrCreateUser(email: string, displayName: string): Promise<{ user: UserRecord; created: boolean }> {
  try {
    const user = await auth.getUserByEmail(email);
    return { user, created: false };
  } catch (err: unknown) {
    if ((err as { code?: string }).code !== 'auth/user-not-found') {
      throw err;
    }
    const user = await auth.createUser({ email, displayName, emailVerified: false });
    return { user, created: true };
  }
}

/** Un compte ne peut appartenir qu'à une seule entreprise dans le MVP. */
export function assertFreeOrSameCompany(user: UserRecord, companyId: string): void {
  const claims = user.customClaims ?? {};
  if (claims.role === 'super_admin') {
    throw new HttpsError('failed-precondition', 'Ce compte est un compte éditeur.');
  }
  if (claims.companyId && claims.companyId !== companyId) {
    throw new HttpsError('already-exists', 'Cette adresse e-mail est déjà rattachée à une autre entreprise.');
  }
}

/**
 * Lien de première connexion (définition du mot de passe).
 * Renvoyé à l'appelant uniquement dans l'émulateur ; en production,
 * il sera envoyé par e-mail (Sprint 1, tâche « envoi des invitations »).
 */
export async function invitationLinkForDev(email: string): Promise<string | undefined> {
  if (!isEmulator) return undefined;
  return auth.generatePasswordResetLink(email);
}
