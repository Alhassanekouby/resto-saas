/**
 * Sprint 5 — Écran public (P1, scénario 11) et plan de salle (T1).
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';
const R = ['companies', A, 'restaurants', 'rA1'] as const;

const ctx = (uid: string, claims: Record<string, unknown>) => env.authenticatedContext(uid, claims).firestore();
const manager = () => ctx('managerA1', { role: 'manager', companyId: A, restaurantIds: ['rA1'] });
const server = () => ctx('serverA1', { role: 'server', companyId: A, restaurantIds: ['rA1'] });
const visitor = () => env.unauthenticatedContext().firestore();

function table(uid: string, overrides: Record<string, unknown> = {}) {
  return {
    label: '12', zone: 'Terrasse', seats: 4, status: 'free', companyId: A, restaurantId: 'rA1',
    createdAt: serverTimestamp(), createdBy: uid, updatedAt: serverTimestamp(), updatedBy: uid,
    ...overrides,
  };
}

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-floor-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, ...R, 'public_board', 'cmd1'), { displayNumber: '018', status: 'ready' });
    await setDoc(doc(db, ...R, 'tables', 't5'), {
      label: '5', status: 'occupied', seats: 2, companyId: A, restaurantId: 'rA1',
      createdAt: new Date('2026-01-01'), createdBy: 'managerA1', updatedAt: new Date('2026-01-01'), updatedBy: 'managerA1',
    });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Scénario 11 — écran public', () => {
  it('l\'écran de la salle lit les numéros sans connexion', async () => {
    await assertSucceeds(getDocs(collection(visitor(), ...R, 'public_board')));
  });
  it('personne n\'écrit sur l\'écran public depuis une application', async () => {
    await assertFails(setDoc(doc(manager(), ...R, 'public_board', 'faux'), { displayNumber: '999', status: 'ready' }));
  });
});

describe('Plan de salle', () => {
  it('le gérant crée une table', async () => {
    await assertSucceeds(setDoc(doc(manager(), ...R, 'tables', 't12'), table('managerA1')));
  });
  it('refuse un numéro de table au mauvais format', async () => {
    await assertFails(setDoc(doc(manager(), ...R, 'tables', 'tx'), table('managerA1', { label: 'table/12?' })));
  });
  it('le serveur ne crée pas de table', async () => {
    await assertFails(setDoc(doc(server(), ...R, 'tables', 't13'), table('serverA1')));
  });
  it('le serveur passe une table « à nettoyer » puis « libre »', async () => {
    const ref = doc(server(), ...R, 'tables', 't5');
    await assertSucceeds(updateDoc(ref, { status: 'cleaning', updatedAt: serverTimestamp(), updatedBy: 'serverA1' }));
    await assertSucceeds(updateDoc(ref, { status: 'free', updatedAt: serverTimestamp(), updatedBy: 'serverA1' }));
  });
  it('le serveur ne renomme pas une table et n\'invente pas de statut', async () => {
    const ref = doc(server(), ...R, 'tables', 't5');
    await assertFails(updateDoc(ref, { label: '99', updatedAt: serverTimestamp(), updatedBy: 'serverA1' }));
    await assertFails(updateDoc(ref, { status: 'reserved', updatedAt: serverTimestamp(), updatedBy: 'serverA1' }));
  });
  it('un visiteur ne voit pas le plan de salle', async () => {
    await assertFails(getDoc(doc(visitor(), ...R, 'tables', 't5')));
  });
});
