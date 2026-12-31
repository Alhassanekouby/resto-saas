import { createHmac } from 'crypto';
import {
  canManageCredentials, passwordProblem, usernameToEmail, isUsernameEmail, emailToUsername,
} from '../src/domain/credentials';
import {
  directProvidersFor, accountFieldsProblem, maskFields, mergeFields, msisdn,
} from '../src/domain/merchantAccounts';
import { directConnector } from '../src/payments/direct';

const sa = { role: 'super_admin' as const };
const admin = { role: 'company_admin' as const, companyId: 'A', restaurantIds: [] };
const owner = { role: 'owner' as const, companyId: 'A', restaurantIds: [] };
const manager = { role: 'manager' as const, companyId: 'A', restaurantIds: ['r1'] };
const cook = { role: 'cook' as const, companyId: 'A', restaurantIds: ['r1'] };

describe('gestion des identifiants', () => {
  test('super administrateur : tous les comptes des entreprises', () => {
    expect(canManageCredentials(sa, { uid: 'x', role: 'company_admin', companyId: 'A' }, 'sa').allowed).toBe(true);
    expect(canManageCredentials(sa, { uid: 'y', role: 'super_admin' }, 'sa').allowed).toBe(false);
  });
  test('administrateur : toute son entreprise, pas une autre, pas lui-même', () => {
    expect(canManageCredentials(admin, { uid: 'm', role: 'manager', companyId: 'A' }, 'a').allowed).toBe(true);
    expect(canManageCredentials(admin, { uid: 'm', role: 'manager', companyId: 'B' }, 'a').allowed).toBe(false);
    expect(canManageCredentials(admin, { uid: 'a', role: 'company_admin', companyId: 'A' }, 'a').allowed).toBe(false);
  });
  test('propriétaire : pas les administrateurs', () => {
    expect(canManageCredentials(owner, { uid: 'a', role: 'company_admin', companyId: 'A' }, 'o').allowed).toBe(false);
    expect(canManageCredentials(owner, { uid: 'm', role: 'manager', companyId: 'A' }, 'o').allowed).toBe(true);
  });
  test('gérant : employés de ses établissements uniquement', () => {
    expect(canManageCredentials(manager, { uid: 'c', role: 'cook', companyId: 'A', restaurantIds: ['r1'] }, 'm').allowed).toBe(true);
    expect(canManageCredentials(manager, { uid: 'c', role: 'cook', companyId: 'A', restaurantIds: ['r2'] }, 'm').allowed).toBe(false);
    expect(canManageCredentials(manager, { uid: 'o', role: 'owner', companyId: 'A' }, 'm').allowed).toBe(false);
  });
  test('un cuisinier ne gère personne', () => {
    expect(canManageCredentials(cook, { uid: 's', role: 'server', companyId: 'A', restaurantIds: ['r1'] }, 'c').allowed).toBe(false);
  });
  test('mot de passe et identifiant', () => {
    expect(passwordProblem('abc')).not.toBeNull();
    expect(passwordProblem('abcdefgh')).not.toBeNull();
    expect(passwordProblem('Conakry224')).toBeNull();
    const e = usernameToEmail('Awa.Cuisine');
    expect(e).toBe('awa.cuisine@identifiant.restosaas.invalid');
    expect(isUsernameEmail(e)).toBe(true);
    expect(emailToUsername(e)).toBe('awa.cuisine');
  });
});

describe('comptes marchands des restaurants', () => {
  test('opérateurs proposés par pays', () => {
    expect(directProvidersFor('GN').map((d) => d.id)).toEqual(['orange_money', 'mtn_momo']);
    expect(directProvidersFor('SN').map((d) => d.id)).toEqual(['orange_money', 'wave']);
    expect(directProvidersFor('CV')).toEqual([]);
  });
  test('champs obligatoires, masquage et conservation des secrets', () => {
    expect(accountFieldsProblem('wave', { apiKey: 'k' })).toContain('Secret du webhook');
    expect(maskFields('wave', { apiKey: 'wave_sn_prod_123456', webhookSecret: 'whsec_abcd' }))
      .toEqual({ apiKey: '••••3456', webhookSecret: '••••abcd' });
    expect(mergeFields('wave', { apiKey: 'old', webhookSecret: 's' }, { apiKey: '', webhookSecret: 'new' }))
      .toEqual({ apiKey: 'old', webhookSecret: 'new' });
    expect(msisdn('+224 621 00 01 23')).toBe('224621000123');
  });
  test('Wave : signature des notifications vérifiée', async () => {
    const c = directConnector('wave', {
      companyId: 'A', restaurantId: 'r1', mode: 'live', fields: { apiKey: 'k', webhookSecret: 'secret' },
      webhookBase: 'https://x', returnBase: 'https://y',
    });
    const body = JSON.stringify({ type: 'checkout.session.completed', data: { client_reference: 'p1' } });
    const t = String(Math.floor(Date.now() / 1000));
    const v1 = createHmac('sha256', 'secret').update(t + body).digest('hex');
    const p = { id: 'p1', providerRef: 'cos_1', amount: 1000, meta: {} };
    expect(await c.verifyWebhook({ 'wave-signature': `t=${t},v1=${v1}` }, body, p)).toBe(true);
    expect(await c.verifyWebhook({ 'wave-signature': `t=${t},v1=${'0'.repeat(64)}` }, body, p)).toBe(false);
    expect(await c.verifyWebhook({}, body, p)).toBe(false);
  });
});
