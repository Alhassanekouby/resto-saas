/**
 * Sprint 3 — Menu public (QR code) et suivi de commande (C1, C3).
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, where } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';
const R = ['companies', A, 'restaurants', 'rA1'] as const;

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-ordering-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, ...R), { id: 'rA1', companyId: A, name: 'Jamla', status: 'active', currency: 'GNF' });
    await setDoc(doc(db, 'companies', A, 'restaurants', 'closed'), { id: 'closed', companyId: A, status: 'suspended' });
    await setDoc(doc(db, ...R, 'categories', 'plats'), { name: 'Plats', active: true });
    await setDoc(doc(db, ...R, 'categories', 'cachee'), { name: 'Cachée', active: false });
    await setDoc(doc(db, ...R, 'products', 'riz'), { name: 'Riz gras', status: 'active', available: true, price: 45000 });
    await setDoc(doc(db, ...R, 'products', 'ancien'), { name: 'Ancien plat', status: 'inactive', available: false, price: 1 });
    await setDoc(doc(db, ...R, 'orders', 'cmd1'), { status: 'new', customerUid: 'client1', total: 45000 });
    await setDoc(doc(db, ...R, 'kitchen_tasks', 'cmd1_grillades'), { orderId: 'cmd1', station: 'grillades', status: 'pending', open: true });
  });
});

afterAll(async () => {
  await env.cleanup();
});

const visitor = () => env.unauthenticatedContext().firestore();
const client = (uid: string) => env.authenticatedContext(uid, { firebase: { sign_in_provider: 'anonymous' } }).firestore();

describe('Scénario 6 — menu consulté par QR code, sans compte', () => {
  it('lit la fiche d\'un établissement ouvert', async () => {
    await assertSucceeds(getDoc(doc(visitor(), ...R)));
  });
  it('ne lit pas un établissement suspendu', async () => {
    await assertFails(getDoc(doc(visitor(), 'companies', A, 'restaurants', 'closed')));
  });
  it('ne peut pas lister les établissements d\'une entreprise', async () => {
    await assertFails(getDocs(collection(visitor(), 'companies', A, 'restaurants')));
  });
  it('lit les catégories visibles et les produits actifs', async () => {
    await assertSucceeds(getDocs(query(collection(visitor(), ...R, 'categories'), where('active', '==', true))));
    await assertSucceeds(getDocs(query(collection(visitor(), ...R, 'products'), where('status', '==', 'active'))));
  });
  it('ne lit ni les catégories masquées ni les produits inactifs', async () => {
    await assertFails(getDoc(doc(visitor(), ...R, 'categories', 'cachee')));
    await assertFails(getDoc(doc(visitor(), ...R, 'products', 'ancien')));
    await assertFails(getDocs(collection(visitor(), ...R, 'products')));
  });
  it('ne peut rien écrire dans le menu', async () => {
    await assertFails(setDoc(doc(client('client1'), ...R, 'products', 'pirate'), { name: 'x' }));
  });
});

describe('Suivi de commande', () => {
  it('le client lit SA commande', async () => {
    await assertSucceeds(getDoc(doc(client('client1'), ...R, 'orders', 'cmd1')));
  });
  it('un autre client ou un visiteur ne la lit pas', async () => {
    await assertFails(getDoc(doc(client('client2'), ...R, 'orders', 'cmd1')));
    await assertFails(getDoc(doc(visitor(), ...R, 'orders', 'cmd1')));
  });
  it('personne ne crée ou ne modifie une commande directement', async () => {
    await assertFails(setDoc(doc(client('client1'), ...R, 'orders', 'cmd2'), { status: 'new', customerUid: 'client1', total: 1 }));
    await assertFails(setDoc(doc(client('client1'), ...R, 'orders', 'cmd1'), { status: 'paid', customerUid: 'client1' }));
  });
  it('le personnel de l\'établissement lit les commandes', async () => {
    const staff = env.authenticatedContext('serverA1', { role: 'server', companyId: A, restaurantIds: ['rA1'] }).firestore();
    await assertSucceeds(getDocs(collection(staff, ...R, 'orders')));
  });
});

describe('Écran cuisine (Sprint 4)', () => {
  const cook = () => env.authenticatedContext('cookA1', { role: 'cook', companyId: A, restaurantIds: ['rA1'] }).firestore();
  it('le cuisinier lit les tickets ouverts de son établissement', async () => {
    await assertSucceeds(getDocs(query(collection(cook(), ...R, 'kitchen_tasks'), where('open', '==', true))));
  });
  it('le cuisinier ne modifie pas un ticket directement (passage par le serveur)', async () => {
    await assertFails(setDoc(doc(cook(), ...R, 'kitchen_tasks', 'cmd1_grillades'), { status: 'done' }));
  });
  it('un client ne voit pas les tickets cuisine', async () => {
    await assertFails(getDoc(doc(client('client1'), ...R, 'kitchen_tasks', 'cmd1_grillades')));
  });
});
