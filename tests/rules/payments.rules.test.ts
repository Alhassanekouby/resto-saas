/**
 * Sprint 6 — Paiements, caisse, tickets ($1 à $4).
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';
const R = ['companies', A, 'restaurants', 'rA1'] as const;

const ctx = (uid: string, claims: Record<string, unknown>) => env.authenticatedContext(uid, claims).firestore();
const cashier = () => ctx('cashierA1', { role: 'cashier', companyId: A, restaurantIds: ['rA1'] });
const manager = () => ctx('managerA1', { role: 'manager', companyId: A, restaurantIds: ['rA1'] });
const cook = () => ctx('cookA1', { role: 'cook', companyId: A, restaurantIds: ['rA1'] });
const server = () => ctx('serverA1', { role: 'server', companyId: A, restaurantIds: ['rA1'] });
const otherCashier = () => ctx('cashierB1', { role: 'cashier', companyId: 'companyB', restaurantIds: ['rB1'] });
const customer = () => ctx('anon1', { firebase: { sign_in_provider: 'anonymous' } });
const stranger = () => ctx('anon2', { firebase: { sign_in_provider: 'anonymous' } });

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-payments-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    const db = c.firestore();
    await setDoc(doc(db, ...R, 'orders', 'o1'), { total: 80000, customerUid: 'anon1', status: 'served' });
    await setDoc(doc(db, ...R, 'payments', 'p1'), { orderId: 'o1', method: 'cash', amount: 80000, status: 'succeeded' });
    await setDoc(doc(db, ...R, 'cash_sessions', 's1'), { status: 'closed', openingFloat: 100000, difference: 0 });
    await setDoc(doc(db, ...R, 'receipts', 'o1'), { number: '2026-000001', total: 80000 });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('$2 — paiements', () => {
  it('le caissier et le responsable voient les paiements', async () => {
    await assertSucceeds(getDoc(doc(cashier(), ...R, 'payments', 'p1')));
    await assertSucceeds(getDoc(doc(manager(), ...R, 'payments', 'p1')));
  });
  it('le cuisinier, le serveur et une autre entreprise ne les voient pas', async () => {
    await assertFails(getDoc(doc(cook(), ...R, 'payments', 'p1')));
    await assertFails(getDoc(doc(server(), ...R, 'payments', 'p1')));
    await assertFails(getDoc(doc(otherCashier(), ...R, 'payments', 'p1')));
  });
  it('personne n\'écrit un paiement depuis une application', async () => {
    await assertFails(setDoc(doc(manager(), ...R, 'payments', 'faux'), { orderId: 'o1', amount: 80000, status: 'succeeded' }));
    await assertFails(updateDoc(doc(cashier(), ...R, 'payments', 'p1'), { amount: 1 }));
  });
});

describe('Scénario 21 — session de caisse clôturée', () => {
  it('est consultable mais non modifiable', async () => {
    await assertSucceeds(getDoc(doc(manager(), ...R, 'cash_sessions', 's1')));
    await assertFails(updateDoc(doc(manager(), ...R, 'cash_sessions', 's1'), { difference: 5000 }));
  });
});

describe('$2 — ticket de caisse', () => {
  it('le client qui a commandé lit son ticket, pas un autre client', async () => {
    await assertSucceeds(getDoc(doc(customer(), ...R, 'receipts', 'o1')));
    await assertFails(getDoc(doc(stranger(), ...R, 'receipts', 'o1')));
  });
  it('le ticket est figé', async () => {
    await assertFails(updateDoc(doc(manager(), ...R, 'receipts', 'o1'), { total: 1 }));
  });
});
