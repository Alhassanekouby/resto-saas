/**
 * Comptes marchands des restaurants (Orange Money, Wave, MTN MoMo) :
 * raccordement depuis le back-office, test, utilisation pour les paiements
 * et notifications des opérateurs.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { encryptJson, decryptJson } from '../lib/crypto';
import { restaurantRefOf } from '../lib/settlement';
import { canViewDashboard } from '../domain/permissions';
import {
  merchantAccountRefSchema, saveMerchantAccountSchema, paymentOptionsSchema,
} from '../domain/schemas';
import {
  DirectProvider, DIRECT_PROVIDER_DEFS, AccountMode, directProvidersFor, accountFieldsProblem, maskFields,
  mergeFields, providerForMethod,
} from '../domain/merchantAccounts';
import { directConnector, DirectConnector, OperatorError, PaymentForCheck, PaymentState } from '../payments/direct';
import { isEmulator } from '../payments/provider';
import { localized } from '../i18n/translate';

const accountRef = (c: string, r: string, p: DirectProvider) =>
  restaurantRefOf(c, r).collection('merchant_accounts').doc(p);
const fieldsContext = (c: string, r: string, p: DirectProvider) => `merchant/${c}/${r}/${p}`;

function projectId(): string {
  return process.env.GCLOUD_PROJECT ?? process.env.GCP_PROJECT ?? 'demo-resto-saas';
}

/** Adresse de base des notifications des opérateurs. */
export function webhookBase(): string {
  return isEmulator()
    ? `http://127.0.0.1:5001/${projectId()}/europe-west1/paymentProviderWebhook`
    : `https://europe-west1-${projectId()}.cloudfunctions.net/paymentProviderWebhook`;
}

/** Appli client (retour après paiement). Réglable : CLIENT_APP_URL dans functions/.env.<projet>. */
function returnBase(): string {
  return process.env.CLIENT_APP_URL ?? (isEmulator() ? 'http://localhost:5050' : `https://${projectId()}-menu.web.app`);
}

interface StoredAccount {
  provider: DirectProvider;
  mode: AccountMode;
  enabled: boolean;
  status: 'untested' | 'connected' | 'error';
  fields: Record<string, string>;
}

async function loadAccount(c: string, r: string, p: DirectProvider): Promise<StoredAccount | null> {
  const snap = await accountRef(c, r, p).get();
  if (!snap.exists) return null;
  const enc = snap.get('fieldsEnc');
  return {
    provider: p,
    mode: snap.get('mode') === 'live' ? 'live' : 'sandbox',
    enabled: snap.get('enabled') !== false,
    status: snap.get('status') ?? 'untested',
    fields: typeof enc === 'string' ? decryptJson<Record<string, string>>(enc, fieldsContext(c, r, p)) : {},
  };
}

function connectorOf(c: string, r: string, a: StoredAccount): DirectConnector {
  return directConnector(a.provider, {
    companyId: c, restaurantId: r, mode: a.mode, fields: a.fields, webhookBase: webhookBase(), returnBase: returnBase(),
  });
}

/**
 * Connecteur direct utilisable pour ce moyen de paiement : compte du
 * restaurant activé ET testé avec succès. Sinon null (agrégateur ensuite).
 */
export async function directConnectorFor(c: string, r: string, method: string): Promise<DirectConnector | null> {
  const p = providerForMethod(method);
  if (!p) return null;
  const a = await loadAccount(c, r, p);
  if (!a || !a.enabled || a.status !== 'connected') return null;
  return connectorOf(c, r, a);
}

/** Moyens raccordés en direct et prêts (pour paymentOptions). */
export async function readyDirectMethods(c: string, r: string): Promise<Set<string>> {
  const snap = await restaurantRefOf(c, r).collection('merchant_accounts').get();
  return new Set(snap.docs
    .filter((d) => d.get('enabled') !== false && d.get('status') === 'connected')
    .map((d) => DIRECT_PROVIDER_DEFS[d.id as DirectProvider]?.method)
    .filter((m): m is NonNullable<typeof m> => Boolean(m)));
}

function requireManager(request: Parameters<typeof requireCaller>[0], c: string, r: string) {
  const caller = requireCaller(request);
  enforce(canViewDashboard(caller.claims, c, r));
  return caller;
}

async function countryOf(c: string, r: string): Promise<string> {
  const [company, restaurant] = await Promise.all([db.collection('companies').doc(c).get(), restaurantRefOf(c, r).get()]);
  if (!restaurant.exists) throw new HttpsError('not-found', 'Établissement introuvable.');
  return String(restaurant.get('country') ?? company.get('country') ?? '');
}

/** État des raccordements d'un établissement (sans aucun secret). */
export const listMerchantAccounts = onCall(callableOptions, localized(async (request) => {
  const input = parseInput(paymentOptionsSchema, request.data);
  requireManager(request, input.companyId, input.restaurantId);
  const country = await countryOf(input.companyId, input.restaurantId);
  const snaps = await restaurantRefOf(input.companyId, input.restaurantId).collection('merchant_accounts').get();
  const byId = new Map(snaps.docs.map((d) => [d.id, d]));
  return {
    country,
    providers: directProvidersFor(country).map((def) => {
      const d = byId.get(def.id);
      return {
        id: def.id,
        name: def.name,
        portal: def.portal,
        fields: def.fields,
        webhookUrl: `${webhookBase()}/${def.id}/${input.companyId}/${input.restaurantId}`,
        account: d ? {
          mode: d.get('mode') ?? 'sandbox',
          enabled: d.get('enabled') !== false,
          status: d.get('status') ?? 'untested',
          masked: d.get('masked') ?? {},
          lastTest: d.get('lastTest') ?? null,
        } : null,
      };
    }),
  };
}));

export const saveMerchantAccount = onCall(callableOptions, localized(async (request) => {
  const input = parseInput(saveMerchantAccountSchema, request.data);
  const caller = requireManager(request, input.companyId, input.restaurantId);
  const country = await countryOf(input.companyId, input.restaurantId);
  if (!directProvidersFor(country).some((d) => d.id === input.provider)) {
    throw new HttpsError('failed-precondition', 'Cet opérateur n\'est pas proposé dans le pays de l\'établissement.');
  }
  const previous = await loadAccount(input.companyId, input.restaurantId, input.provider);
  const fields = mergeFields(input.provider, previous?.fields ?? {}, input.fields);
  const problem = accountFieldsProblem(input.provider, fields);
  if (problem) throw new HttpsError('invalid-argument', problem);
  const changedKeys = JSON.stringify(fields) !== JSON.stringify(previous?.fields ?? {}) || previous?.mode !== input.mode;
  const batch = db.batch();
  batch.set(accountRef(input.companyId, input.restaurantId, input.provider), {
    provider: input.provider,
    mode: input.mode,
    enabled: input.enabled,
    // Nouvelles clés : à tester avant d'encaisser.
    status: changedKeys ? 'untested' : (previous?.status ?? 'untested'),
    fieldsEnc: encryptJson(fields, fieldsContext(input.companyId, input.restaurantId, input.provider)),
    masked: maskFields(input.provider, fields),
    updatedAt: FieldValue.serverTimestamp(),
    updatedBy: caller.uid,
  }, { merge: true });
  writeAudit(batch, {
    companyId: input.companyId, action: 'merchant_account.saved', actor: caller,
    targetType: 'restaurant', targetId: input.restaurantId,
    details: { provider: input.provider, mode: input.mode, enabled: input.enabled, keysChanged: changedKeys },
  });
  await batch.commit();
  return { ok: true, status: changedKeys ? 'untested' : previous?.status };
}));

export const testMerchantAccount = onCall({ ...callableOptions, timeoutSeconds: 60 }, localized(async (request) => {
  const input = parseInput(merchantAccountRefSchema, request.data);
  const caller = requireManager(request, input.companyId, input.restaurantId);
  const account = await loadAccount(input.companyId, input.restaurantId, input.provider);
  if (!account) throw new HttpsError('not-found', 'Aucun compte enregistré pour cet opérateur.');
  let result: { ok: boolean; message: string };
  try {
    result = await connectorOf(input.companyId, input.restaurantId, account).test();
  } catch (err) {
    result = { ok: false, message: err instanceof OperatorError ? err.message : 'Test impossible, réessayez.' };
  }
  await accountRef(input.companyId, input.restaurantId, input.provider).update({
    status: result.ok ? 'connected' : 'error',
    lastTest: { ok: result.ok, message: result.message, at: FieldValue.serverTimestamp(), by: caller.uid },
  });
  return result;
}));

export const deleteMerchantAccount = onCall(callableOptions, localized(async (request) => {
  const input = parseInput(merchantAccountRefSchema, request.data);
  const caller = requireManager(request, input.companyId, input.restaurantId);
  const batch = db.batch();
  batch.delete(accountRef(input.companyId, input.restaurantId, input.provider));
  writeAudit(batch, {
    companyId: input.companyId, action: 'merchant_account.deleted', actor: caller,
    targetType: 'restaurant', targetId: input.restaurantId, details: { provider: input.provider },
  });
  await batch.commit();
  return { ok: true };
}));

/** Paiement en attente fait avec un compte direct : statut réel auprès de l'opérateur. */
export async function directPaymentState(
  c: string, r: string, payment: FirebaseFirestore.DocumentSnapshot,
): Promise<{ state: PaymentState; connector: DirectConnector; check: PaymentForCheck } | null> {
  const p = providerForMethod(String(payment.get('method')));
  if (!p || payment.get('directAccount') !== true) return null;
  const account = await loadAccount(c, r, p);
  if (!account) return null;
  const connector = connectorOf(c, r, account);
  const metaEnc = payment.get('providerMetaEnc');
  const check: PaymentForCheck = {
    id: payment.id,
    providerRef: String(payment.get('providerRef') ?? ''),
    amount: Number(payment.get('chargedAmount') ?? payment.get('amount')),
    meta: typeof metaEnc === 'string' ? decryptJson<Record<string, string>>(metaEnc, `payment/${payment.id}:meta`) : {},
  };
  return { state: await connector.checkStatus(check), connector, check };
}
