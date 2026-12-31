/**
 * Comptes marchands (Orange Money, Wave, MTN MoMo) : clés chiffrées que
 * personne ne lit ni n'écrit depuis les applications, pas même la direction.
 */
import { readFileSync } from 'fs';
import { resolve } from 'path';
import {
  assertFails, initializeTestEnvironment, RulesTestEnvironment,
} from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, setDoc } from 'firebase/firestore';

let env: RulesTestEnvironment;
const adminA = { uid: 'adminA', claims: { role: 'company_admin', companyId: 'A', restaurantIds: [] } };
const managerA = { uid: 'managerA', claims: { role: 'manager', companyId: 'A', restaurantIds: ['r1'] } };
const superAdmin = { uid: 'sa', claims: { role: 'super_admin' } };
const as = (u: { uid: string; claims: Record<string, unknown> }) => env.authenticatedContext(u.uid, u.claims).firestore();
const path = 'companies/A/restaurants/r1/merchant_accounts/wave';

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-resto-saas-merchant',
    firestore: { rules: readFileSync(resolve(__dirname, '../../firestore.rules'), 'utf8') },
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), path), { provider: 'wave', fieldsEnc: 'v1:x.y.z', status: 'connected' });
  });
});

afterAll(async () => {
  await env.cleanup();
});

describe('Comptes marchands des restaurants', () => {
  it('illisibles depuis les applications', async () => {
    await assertFails(getDoc(doc(as(adminA), path)));
    await assertFails(getDoc(doc(as(managerA), path)));
    await assertFails(getDoc(doc(as(superAdmin), path)));
    await assertFails(getDocs(collection(as(adminA), 'companies/A/restaurants/r1/merchant_accounts')));
  });

  it('aucune écriture depuis les applications', async () => {
    await assertFails(setDoc(doc(as(adminA), path), { fieldsEnc: 'pirate' }));
  });
});
