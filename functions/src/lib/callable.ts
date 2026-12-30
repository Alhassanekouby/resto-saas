import { HttpsError, CallableRequest, CallableOptions } from 'firebase-functions/v2/https';
import { z } from 'zod';
import { Decision } from '../domain/permissions';
import { ROLES, Role, UserClaims } from '../domain/roles';
import { dataEncryptionKey } from './crypto';

/** Lit les claims de l'appelant ; refuse les appels non authentifiés. */
export function requireCaller(request: CallableRequest): { uid: string; claims: UserClaims } {
  if (!request.auth) {
    throw new HttpsError('unauthenticated', 'Connexion requise.');
  }
  const token = request.auth.token as Record<string, unknown>;
  const role = token.role as Role | undefined;
  if (!role || !ROLES.includes(role)) {
    throw new HttpsError('permission-denied', 'Aucun rôle attribué à ce compte.');
  }
  return {
    uid: request.auth.uid,
    claims: {
      role,
      companyId: typeof token.companyId === 'string' ? token.companyId : undefined,
      restaurantIds: Array.isArray(token.restaurantIds) ? (token.restaurantIds as string[]) : [],
    },
  };
}

/** Valide les données envoyées par le client avec un schéma zod. */
export function parseInput<S extends z.ZodTypeAny>(schema: S, data: unknown): z.output<S> {
  const result = schema.safeParse(data);
  if (!result.success) {
    const details = result.error.issues.map((i) => `${i.path.join('.')} : ${i.message}`);
    throw new HttpsError('invalid-argument', 'Données invalides.', { details });
  }
  return result.data;
}

export function enforce(decision: Decision): void {
  if (!decision.allowed) {
    throw new HttpsError('permission-denied', decision.reason);
  }
}

/**
 * Options communes des Cloud Functions appelables.
 * App Check : quand ENFORCE_APP_CHECK=true (fichier functions/.env.<projet>),
 * seuls les appels venant de VOS applications (navigateur vérifié par
 * reCAPTCHA, téléphone vérifié par Play Integrity) sont acceptés.
 * À activer une fois les applications construites avec leur clé App Check.
 */
export const callableOptions: CallableOptions = {
  enforceAppCheck: process.env.ENFORCE_APP_CHECK === 'true',
  // Clé de chiffrement des données sensibles (Secret Manager).
  secrets: [dataEncryptionKey],
};
