/**
 * Galaxie partenaire : annuaire public quand le super administrateur l'a
 * activé ; fiches non publiées invisibles ; aucune écriture depuis les applis.
 * Fiche d'établissement : ville, GPS et pourboires modifiables par la direction.
 *
 * Lancement : émulateur Firestore dans un onglet, puis
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm --prefix tests/rules test
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails, assertSucceeds, initializeTestEnvironment, RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where, serverTimestamp } from 'firebase/firestore';

let env: RulesTestEnvironment;
const superAdmin = { uid: 'sa', claims: { role: 'super_admin' } };
const adminA = { uid: 'adminA', claims: { role: 'company_admin', companyId: 'A', restaurantIds: [] } };
const serverA = { uid: 'serverA', claims: { role: 'server', companyId: 'A', restaurantIds: ['r1'] } };
const as = (u: { uid: string; claims: Record<string, unknown> }) => env.authenticatedContext(u.uid, u.claims).firestore();

async function setEnabled(enabled: boolean) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), 'platform/settings'), { marketplaceEnabled: enabled });
  });
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-resto-saas-galaxy',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'marketplace/A_r1'), { name: 'Kaloum', city: 'Conakry', listed: true });
    await setDoc(doc(db, 'marketplace/B_r9'), { name: 'Retiré', city: 'Dakar', listed: false });
    await setDoc(doc(db, 'companies/A/restaurants/r1'), {
      name: 'Kaloum', status: 'active', address: 'Rue', phone: '+224', currency: 'GNF',
    });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Galaxie partenaire', () => {
  it('fermée tant que le super administrateur ne l\'a pas activée', async () => {
    await setEnabled(false);
    const visitor = env.unauthenticatedContext().firestore();
    await assertFails(getDocs(query(collection(visitor, 'marketplace'), where('listed', '==', true))));
    await assertSucceeds(getDoc(doc(visitor, 'platform/settings')));
  });

  it('active : tout le monde voit les fiches publiées, pas les autres', async () => {
    await setEnabled(true);
    const visitor = env.unauthenticatedContext().firestore();
    await assertSucceeds(getDocs(query(collection(visitor, 'marketplace'), where('listed', '==', true))));
    await assertFails(getDoc(doc(visitor, 'marketplace/B_r9')));
    await assertFails(getDocs(collection(visitor, 'marketplace')));
  });

  it('le super administrateur voit toutes les fiches ; personne n\'écrit', async () => {
    await assertSucceeds(getDocs(collection(as(superAdmin), 'marketplace')));
    await assertFails(setDoc(doc(as(superAdmin), 'platform/settings'), { marketplaceEnabled: false }));
    await assertFails(setDoc(doc(as(adminA), 'marketplace/A_r1'), { name: 'X', listed: true }));
  });

  it('la direction renseigne ville, GPS et pourboires ; pas le serveur', async () => {
    const info = {
      city: 'Conakry', gps: { lat: 9.5, lng: -13.7 }, tipsEnabled: true, tipPercents: [5, 10, 15],
      updatedAt: serverTimestamp(), updatedBy: 'adminA',
    };
    await assertSucceeds(updateDoc(doc(as(adminA), 'companies/A/restaurants/r1'), info));
    await assertFails(updateDoc(doc(as(serverA), 'companies/A/restaurants/r1'), { ...info, updatedBy: 'serverA' }));
    await assertFails(updateDoc(doc(as(adminA), 'companies/A/restaurants/r1'), {
      ...info, gps: { lat: 300, lng: 0 },
    }));
  });
});
