/**
 * Fidélité — clients, coupons, codes : lecture par la direction et les
 * gérants de l'entreprise, rien pour les autres, aucune écriture client.
 *
 * Lancement : émulateur Firestore dans un onglet, puis
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm --prefix tests/rules test
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails, assertSucceeds, initializeTestEnvironment, RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { doc, getDoc, setDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const A = 'companyA';

const users = {
  adminA: { uid: 'adminA', claims: { role: 'company_admin', companyId: A, restaurantIds: [] } },
  managerA1: { uid: 'managerA1', claims: { role: 'manager', companyId: A, restaurantIds: ['rA1'] } },
  serverA1: { uid: 'serverA1', claims: { role: 'server', companyId: A, restaurantIds: ['rA1'] } },
  adminB: { uid: 'adminB', claims: { role: 'company_admin', companyId: 'companyB', restaurantIds: [] } },
  client: { uid: 'client1', claims: { firebase: { sign_in_provider: 'password' } } },
};
const as = (u: { uid: string; claims: Record<string, unknown> }) =>
  env.authenticatedContext(u.uid, u.claims).firestore();

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-resto-saas-loyalty',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, `companies/${A}/customers/client1`), { uid: 'client1', displayName: 'Awa', referralCode: 'ABC234' });
    await setDoc(doc(db, `companies/${A}/coupons/c1`), { code: 'RAMADAN10', type: 'percent', value: 10, active: true });
    await setDoc(doc(db, `companies/${A}/coupon_codes/RAMADAN10`), { couponId: 'c1' });
    await setDoc(doc(db, `companies/${A}/referral_codes/ABC234`), { uid: 'client1' });
    await setDoc(doc(db, `companies/${A}/settings/loyalty`), { referralEnabled: true });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Fidélité', () => {
  it('la direction et le gérant lisent clients, coupons et réglages', async () => {
    for (const u of [users.adminA, users.managerA1]) {
      await assertSucceeds(getDoc(doc(as(u), `companies/${A}/customers/client1`)));
      await assertSucceeds(getDoc(doc(as(u), `companies/${A}/coupons/c1`)));
      await assertSucceeds(getDoc(doc(as(u), `companies/${A}/settings/loyalty`)));
    }
  });

  it('un serveur, une autre entreprise ou le client lui-même ne lisent pas', async () => {
    for (const u of [users.serverA1, users.adminB, users.client]) {
      await assertFails(getDoc(doc(as(u), `companies/${A}/customers/client1`)));
      await assertFails(getDoc(doc(as(u), `companies/${A}/coupons/c1`)));
    }
  });

  it('les index de codes ne sont lisibles par personne', async () => {
    await assertFails(getDoc(doc(as(users.adminA), `companies/${A}/coupon_codes/RAMADAN10`)));
    await assertFails(getDoc(doc(as(users.client), `companies/${A}/referral_codes/ABC234`)));
  });

  it('aucune écriture depuis les applications', async () => {
    await assertFails(setDoc(doc(as(users.adminA), `companies/${A}/coupons/c2`), { code: 'X', active: true }));
    await assertFails(setDoc(doc(as(users.client), `companies/${A}/customers/client1`), { displayName: 'Moi', status: 'active' }));
    await assertFails(setDoc(doc(as(users.adminA), `companies/${A}/settings/loyalty`), { referralEnabled: false }));
  });
});
