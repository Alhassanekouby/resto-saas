/**
 * Donne le rôle super_admin à un compte existant.
 *
 * Usage (émulateur) :
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
 *   GCLOUD_PROJECT=resto-saas-dev npm run set-super-admin -- ton.email@exemple.com
 *
 * En production, ce script se lance UNE fois, depuis le poste de l'éditeur,
 * avec des identifiants administrateur qui ne sont jamais versionnés.
 */
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

async function main(): Promise<void> {
  const email = process.argv[2];
  if (!email) {
    console.error('Indiquez une adresse e-mail : npm run set-super-admin -- email@exemple.com');
    process.exit(1);
  }
  initializeApp({ projectId: process.env.GCLOUD_PROJECT });
  const auth = getAuth();
  let user;
  try {
    user = await auth.getUserByEmail(email);
  } catch {
    user = await auth.createUser({ email, emailVerified: false });
    console.log(`Compte créé pour ${email}.`);
  }
  await auth.setCustomUserClaims(user.uid, { role: 'super_admin' });
  console.log(`${email} est maintenant super administrateur (uid ${user.uid}).`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
