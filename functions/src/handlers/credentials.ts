/**
 * Identifiants et mots de passe : modification par un responsable
 * (super administrateur, direction de l'entreprise, gérant).
 * Le mot de passe n'est jamais stocké ni journalisé par la plateforme :
 * il est transmis directement à Firebase Authentication.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db, auth } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { setUserCredentialsSchema, companyAccountsSchema } from '../domain/schemas';
import {
  canManageCredentials, passwordProblem, usernameToEmail, isUsernameEmail, emailToUsername,
} from '../domain/credentials';
import { localized } from '../i18n/translate';

export const setUserCredentials = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(setUserCredentialsSchema, request.data);

  let target;
  try {
    target = await auth.getUser(input.targetUid);
  } catch {
    throw new HttpsError('not-found', 'Compte introuvable.');
  }
  const claims = (target.customClaims ?? {}) as { role?: string; companyId?: string; restaurantIds?: string[] };
  enforce(canManageCredentials(caller.claims, { uid: target.uid, ...claims }, caller.uid));

  const update: { email?: string; password?: string } = {};
  const newEmail = input.username ? usernameToEmail(input.username) : input.email;
  if (newEmail && newEmail !== target.email) {
    try {
      const other = await auth.getUserByEmail(newEmail);
      if (other.uid !== target.uid) {
        throw new HttpsError('already-exists', input.username
          ? 'Cet identifiant est déjà utilisé. Choisissez-en un autre.'
          : 'Cette adresse e-mail est déjà utilisée par un autre compte.');
      }
    } catch (err) {
      if (err instanceof HttpsError) throw err;
    }
    update.email = newEmail;
  }
  if (input.password) {
    const problem = passwordProblem(input.password);
    if (problem) throw new HttpsError('invalid-argument', problem);
    update.password = input.password;
  }

  if (update.email || update.password) await auth.updateUser(target.uid, { ...update, emailVerified: false });
  // Nouveau mot de passe : les sessions ouvertes ailleurs sont fermées.
  if (update.password) await auth.revokeRefreshTokens(target.uid);

  const loginEmail = update.email ?? target.email ?? null;
  const username = loginEmail && isUsernameEmail(loginEmail) ? emailToUsername(loginEmail) : null;
  const profile = {
    email: username ? null : loginEmail,
    username,
    ...(update.password ? { mustChangePassword: input.mustChangePassword } : {}),
    credentialsUpdatedAt: FieldValue.serverTimestamp(),
    credentialsUpdatedBy: caller.uid,
  };
  const batch = db.batch();
  batch.set(db.collection('users').doc(target.uid), profile, { merge: true });
  if (claims.companyId) {
    batch.set(db.collection('companies').doc(claims.companyId).collection('employees').doc(target.uid),
      { email: profile.email, username, updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid }, { merge: true });
  }
  writeAudit(batch, {
    companyId: claims.companyId ?? 'platform',
    action: 'user.credentials_changed',
    actor: caller,
    targetType: 'user',
    targetId: target.uid,
    // Jamais le mot de passe : seulement ce qui a changé.
    details: { loginChanged: Boolean(update.email), passwordChanged: Boolean(update.password) },
  });
  await batch.commit();
  return { loginId: username ?? loginEmail, passwordChanged: Boolean(update.password) };
}));

/** Connexion réussie après un mot de passe provisoire : l'obligation est levée. */
export const passwordChanged = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, reconnectez-vous.');
  await db.collection('users').doc(request.auth.uid).set({
    mustChangePassword: false, passwordChangedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
  return { ok: true };
}));

/** Super administrateur : comptes d'une entreprise cliente (pour leurs identifiants). */
export const companyAccounts = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  if (caller.claims.role !== 'super_admin') {
    throw new HttpsError('permission-denied', 'Réservé au super administrateur de la plateforme.');
  }
  const input = parseInput(companyAccountsSchema, request.data);
  const snap = await db.collection('companies').doc(input.companyId).collection('employees').get();
  return {
    accounts: snap.docs.map((d) => ({
      uid: d.id,
      name: `${d.get('firstName') ?? ''} ${d.get('lastName') ?? ''}`.trim(),
      email: d.get('email') ?? null,
      username: d.get('username') ?? null,
      role: d.get('role') ?? null,
      status: d.get('status') ?? null,
    })),
  };
}));
