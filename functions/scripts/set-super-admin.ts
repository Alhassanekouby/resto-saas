/**
 * Crée (ou met à jour) le compte super administrateur.
 *
 * Usage, pendant que les émulateurs tournent :
 *   npm --prefix functions run set-super-admin -- ton.email@exemple.com MotDePasseDeTest
 *
 * Le mot de passe n'est accepté QUE dans l'émulateur. En production,
 * le compte se crée sans mot de passe et l'éditeur définit le sien
 * avec « Mot de passe oublié ? » sur la page de connexion :
 *   GOOGLE_APPLICATION_CREDENTIALS=~/secrets/cle-resto.json GCLOUD_PROJECT=<id-du-projet> \
 *     npm --prefix functions run set-super-admin:prod -- ton.email@exemple.com
 */
import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

async function main(): Promise<void> {
  const [email, password] = process.argv.slice(2);
  if (!email) {
    console.error('Usage : npm --prefix functions run set-super-admin -- email@exemple.com [motDePasse]');
    process.exit(1);
  }
  const onEmulator = Boolean(process.env.FIREBASE_AUTH_EMULATOR_HOST);
  if (password && !onEmulator) {
    console.error('Refusé : un mot de passe ne peut être défini par script que dans l\'émulateur.');
    process.exit(1);
  }

  if (!onEmulator && (!process.env.GCLOUD_PROJECT || !process.env.GOOGLE_APPLICATION_CREDENTIALS)) {
    console.error('Production : indiquez GCLOUD_PROJECT (identifiant du projet) et '
      + 'GOOGLE_APPLICATION_CREDENTIALS (chemin de la clé du compte de service).');
    process.exit(1);
  }
  initializeApp({ projectId: process.env.GCLOUD_PROJECT ?? 'demo-resto-saas' });
  const auth = getAuth();

  let user;
  try {
    user = await auth.getUserByEmail(email);
    if (password) await auth.updateUser(user.uid, { password });
  } catch {
    user = await auth.createUser({ email, password, emailVerified: true });
    console.log(`Compte créé pour ${email}.`);
  }
  await auth.setCustomUserClaims(user.uid, { role: 'super_admin' });
  console.log(`${email} est maintenant super administrateur (uid ${user.uid}).`);
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
