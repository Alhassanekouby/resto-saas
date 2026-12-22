/**
 * Scénarios 1, 2 et 23 du cahier des charges :
 * deux entreprises indépendantes, isolation de leurs données, permissions.
 *
 * Lancement (depuis la racine du projet) :
 *   firebase emulators:exec --only firestore "npm --prefix tests/rules test"
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc, serverTimestamp, collection, getDocs } from 'firebase/firestore';

let env: RulesTestEnvironment;

const A = 'companyA';
const B = 'companyB';

// Jetons simulés (custom claims posés par les Cloud Functions)
const users = {
  superAdmin: { uid: 'sa', claims: { role: 'super_admin' } },
  adminA: { uid: 'adminA', claims: { role: 'company_admin', companyId: A, restaurantIds: [] } },
  managerA1: { uid: 'managerA1', claims: { role: 'manager', companyId: A, restaurantIds: ['rA1'] } },
  serverA1: { uid: 'serverA1', claims: { role: 'server', companyId: A, restaurantIds: ['rA1'] } },
  adminB: { uid: 'adminB', claims: { role: 'company_admin', companyId: B, restaurantIds: [] } },
};

function as(user: { uid: string; claims: Record<string, unknown> }) {
  return env.authenticatedContext(user.uid, user.claims).firestore();
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-rules-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  // Données de départ écrites en contournant les règles (comme le ferait une Cloud Function)
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const c of [A, B]) {
      await setDoc(doc(db, 'companies', c), { id: c, legalName: `Entreprise ${c}`, taxId: '0012345', status: 'active' });
    }
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA1'), { id: 'rA1', companyId: A, name: 'Plateau' });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA2'), { id: 'rA2', companyId: A, name: 'Almadies' });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'rA1', 'products', 'p1'), { name: 'Thiéboudienne', price: 3500 });
    await setDoc(doc(db, 'companies', B, 'restaurants', 'rB1'), { id: 'rB1', companyId: B, name: 'Saint-Louis' });
    await setDoc(doc(db, 'companies', A, 'audit_logs', 'log1'), { action: 'company.created' });
    await setDoc(doc(db, 'users', 'adminA'), { id: 'adminA', companyId: A });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Scénario 2 — isolation entre entreprises', () => {
  it('l\'admin de A lit son entreprise mais pas celle de B', async () => {
    await assertSucceeds(getDoc(doc(as(users.adminA), 'companies', A)));
    await assertFails(getDoc(doc(as(users.adminA), 'companies', B)));
  });
  it('l\'admin de B ne lit ni les établissements ni le catalogue de A', async () => {
    const db = as(users.adminB);
    await assertFails(getDoc(doc(db, 'companies', A, 'restaurants', 'rA1')));
    await assertFails(getDoc(doc(db, 'companies', A, 'restaurants', 'rA1', 'products', 'p1')));
    await assertFails(getDocs(collection(db, 'companies', A, 'restaurants')));
  });
  it('un visiteur non connecté ne lit rien', async () => {
    const db = env.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, 'companies', A)));
    await assertFails(getDoc(doc(db, 'companies', A, 'restaurants', 'rA1')));
  });
});

describe('Scénario 23 — permissions à l\'intérieur d\'une entreprise', () => {
  it('le serveur lit son établissement mais pas un autre', async () => {
    const db = as(users.serverA1);
    await assertSucceeds(getDoc(doc(db, 'companies', A, 'restaurants', 'rA1')));
    await assertSucceeds(getDoc(doc(db, 'companies', A, 'restaurants', 'rA1', 'products', 'p1')));
    await assertFails(getDoc(doc(db, 'companies', A, 'restaurants', 'rA2')));
  });
  it('le serveur ne peut pas modifier l\'établissement', async () => {
    await assertFails(updateDoc(doc(as(users.serverA1), 'companies', A, 'restaurants', 'rA1'), {
      name: 'Pirate', updatedAt: serverTimestamp(), updatedBy: 'serverA1',
    }));
  });
  it('le gérant modifie les coordonnées de SON établissement', async () => {
    await assertSucceeds(updateDoc(doc(as(users.managerA1), 'companies', A, 'restaurants', 'rA1'), {
      phone: '+221 33 111 11 11', updatedAt: serverTimestamp(), updatedBy: 'managerA1',
    }));
  });
  it('le gérant ne peut pas changer le rattachement à l\'entreprise', async () => {
    await assertFails(updateDoc(doc(as(users.managerA1), 'companies', A, 'restaurants', 'rA1'), {
      companyId: B, updatedAt: serverTimestamp(), updatedBy: 'managerA1',
    }));
  });
  it('l\'admin ne peut pas modifier son NINEA lui-même', async () => {
    await assertFails(updateDoc(doc(as(users.adminA), 'companies', A), {
      taxId: '9999999', updatedAt: serverTimestamp(), updatedBy: 'adminA',
    }));
    await assertSucceeds(updateDoc(doc(as(users.adminA), 'companies', A), {
      phone: '+221 77 222 22 22', updatedAt: serverTimestamp(), updatedBy: 'adminA',
    }));
  });
  it('personne ne crée d\'entreprise ni d\'établissement depuis l\'application', async () => {
    await assertFails(setDoc(doc(as(users.adminA), 'companies', 'nouvelle'), { legalName: 'X' }));
    await assertFails(setDoc(doc(as(users.adminA), 'companies', A, 'restaurants', 'rA9'), { name: 'X' }));
    await assertFails(setDoc(doc(as(users.superAdmin), 'companies', 'nouvelle'), { legalName: 'X' }));
  });
  it('personne ne s\'attribue un rôle en écrivant son profil', async () => {
    await assertFails(setDoc(doc(as(users.serverA1), 'users', 'serverA1'), { role: 'company_admin' }));
  });
});

describe('Journal d\'audit', () => {
  it('lisible par l\'admin, invisible pour le serveur, jamais modifiable', async () => {
    await assertSucceeds(getDoc(doc(as(users.adminA), 'companies', A, 'audit_logs', 'log1')));
    await assertFails(getDoc(doc(as(users.serverA1), 'companies', A, 'audit_logs', 'log1')));
    await assertFails(setDoc(doc(as(users.adminA), 'companies', A, 'audit_logs', 'log2'), { action: 'faux' }));
  });
});

describe('Super administrateur', () => {
  it('lit les fiches entreprises et établissements', async () => {
    await assertSucceeds(getDoc(doc(as(users.superAdmin), 'companies', B)));
    await assertSucceeds(getDoc(doc(as(users.superAdmin), 'companies', A, 'restaurants', 'rA1')));
  });
  it('ne lit pas les données opérationnelles d\'un restaurant', async () => {
    await assertFails(getDoc(doc(as(users.superAdmin), 'companies', A, 'restaurants', 'rA1', 'products', 'p1')));
  });
});
