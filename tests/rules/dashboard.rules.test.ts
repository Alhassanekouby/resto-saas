/**
 * Sprint 7 — Tableau de bord (R1) : réservé aux responsables.
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import { assertFails, assertSucceeds, initializeTestEnvironment, RulesTestEnvironment } from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';
const R = ['companies', A, 'restaurants', 'rA1'] as const;
const ctx = (uid: string, claims: Record<string, unknown>) => env.authenticatedContext(uid, claims).firestore();

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'resto-saas-dashboard-test',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (c) => {
    await setDoc(doc(c.firestore(), ...R, 'daily_stats', '2026-12-24'), { revenue: 132000 });
  });
});
afterAll(async () => { await env.cleanup(); });

describe('R1 — statistiques du jour', () => {
  it('le gérant et le propriétaire les consultent', async () => {
    await assertSucceeds(getDoc(doc(ctx('m', { role: 'manager', companyId: A, restaurantIds: ['rA1'] }), ...R, 'daily_stats', '2026-12-24')));
    await assertSucceeds(getDoc(doc(ctx('o', { role: 'owner', companyId: A, restaurantIds: [] }), ...R, 'daily_stats', '2026-12-24')));
  });
  it('le caissier, le serveur et le cuisinier ne les voient pas', async () => {
    for (const role of ['cashier', 'server', 'cook']) {
      await assertFails(getDoc(doc(ctx(role, { role, companyId: A, restaurantIds: ['rA1'] }), ...R, 'daily_stats', '2026-12-24')));
    }
  });
  it('personne ne les modifie depuis une application', async () => {
    await assertFails(setDoc(doc(ctx('o', { role: 'owner', companyId: A, restaurantIds: [] }), ...R, 'daily_stats', '2026-12-24'), { revenue: 1 }));
  });
});
