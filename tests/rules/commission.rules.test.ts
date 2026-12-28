/**
 * Commission de la plateforme : l'éditeur voit tout ; une entreprise voit
 * seulement ses commissions et ses demandes (administrateur, propriétaire) ;
 * personne n'écrit depuis les applications.
 *
 * Lancement : émulateur Firestore dans un onglet, puis
 *   FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 npm --prefix tests/rules test
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails, assertSucceeds, initializeTestEnvironment, RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where } from 'firebase/firestore';

let env: RulesTestEnvironment;
const superAdmin = { uid: 'sa', claims: { role: 'super_admin' } };
const ownerA = { uid: 'ownerA', claims: { role: 'owner', companyId: 'A', restaurantIds: [] } };
const cashierA = { uid: 'cashierA', claims: { role: 'cashier', companyId: 'A', restaurantIds: ['r1'] } };
const adminB = { uid: 'adminB', claims: { role: 'company_admin', companyId: 'B', restaurantIds: [] } };
const as = (u: { uid: string; claims: Record<string, unknown> }) => env.authenticatedContext(u.uid, u.claims).firestore();

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-resto-saas-commission',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'commissions/p1'), { companyId: 'A', amount: 1450, currency: 'GNF', status: 'collected' });
    await setDoc(doc(db, 'commission_remittances/m1'), { companyId: 'A', amount: 1450, status: 'requested' });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Commission de la plateforme', () => {
  it('l\'éditeur voit tout', async () => {
    await assertSucceeds(getDocs(collection(as(superAdmin), 'commissions')));
    await assertSucceeds(getDocs(collection(as(superAdmin), 'commission_remittances')));
  });

  it('l\'entreprise voit les siennes (administrateur, propriétaire)', async () => {
    await assertSucceeds(getDoc(doc(as(ownerA), 'commissions/p1')));
    await assertSucceeds(getDocs(query(collection(as(ownerA), 'commission_remittances'), where('companyId', '==', 'A'))));
  });

  it('ni le caissier, ni une autre entreprise', async () => {
    await assertFails(getDoc(doc(as(cashierA), 'commissions/p1')));
    await assertFails(getDoc(doc(as(adminB), 'commission_remittances/m1')));
    await assertFails(getDocs(collection(as(ownerA), 'commissions')));
  });

  it('aucune écriture depuis les applications', async () => {
    await assertFails(updateDoc(doc(as(ownerA), 'commission_remittances/m1'), { status: 'paid' }));
    await assertFails(setDoc(doc(as(superAdmin), 'commissions/x'), { companyId: 'A', amount: 1 }));
  });
});
