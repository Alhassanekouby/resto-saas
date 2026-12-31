import { onCall, onRequest, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { readSettlement, readOpenSession, orderAmounts, applyPaymentToOrder, restaurantRefOf } from '../lib/settlement';
import {
  recordCashPaymentSchema, initiateMobilePaymentSchema, simulateMobilePaymentSchema, providerNotificationSchema,
  initiateOnlinePaymentSchema, paymentOptionsSchema, savePaymentProvidersSchema, checkPaymentStatusSchema,
} from '../domain/schemas';
import { providerForMethod } from '../domain/merchantAccounts';
import { OperatorError } from '../payments/direct';
import { directConnectorFor, readyDirectMethods, directPaymentState } from './merchantAccounts';
import {
  ElectronicMethod, METHOD_LABELS, isCard, methodsForCountry, providerSettingsFrom, chooseAggregator,
  AGGREGATORS, COUNTRY_WALLETS,
} from '../domain/paymentCatalog';
import { encryptJson, encryptText, dataEncryptionKey } from '../lib/crypto';
import { canActInRestaurant } from '../domain/permissions';
import { CASH_ROLES } from '../domain/cancellation';
import { feeForPayment } from '../domain/commission';
import {
  assertPayableAmount, assertTip, changeDue, remainingDue, normalizePhone, PaymentError, signPayload, verifySignature,
} from '../domain/payments';
import {
  isEmulator, webhookSecret, simulatedProvider, CONNECTORS, connectorReady, ConnectorNotReadyError, PaymentConnector,
  NormalizedNotification, connectorStatus,
} from '../payments/provider';
import { localized, translateMessage, languageOf } from '../i18n/translate';

function asHttps(err: unknown): never {
  if (err instanceof PaymentError) throw new HttpsError('failed-precondition', err.message);
  throw err;
}

/** $2 — Encaissement en espèces, total ou partiel (paiement en plusieurs fois). */
export const recordCashPayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(recordCashPaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));

  try {
    return await db.runTransaction(async (tx) => {
      const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
      // L'identifiant du paiement EST la clé d'idempotence : pas de double encaissement.
      const paymentRef = restaurantRef.collection('payments').doc(input.idempotencyKey);
      const existing = await tx.get(paymentRef);
      if (existing.exists) {
        return { paymentId: paymentRef.id, change: existing.get('change'), duplicate: true };
      }
      const reads = await readSettlement(tx, input.companyId, input.restaurantId, input.orderId);
      const session = await readOpenSession(tx, restaurantRef);
      if (reads.order.get('status') === 'cancelled') {
        throw new PaymentError('Cette commande est annulée.');
      }
      const { total, paid, refunded } = orderAmounts(reads.order);
      // Un paiement mobile en attente réserve sa part : pas de trop-perçu s'il aboutit.
      const pendingSum = reads.orderPayments.docs
        .filter((d) => d.get('status') === 'pending')
        .reduce((s, d) => s + Number(d.get('amount')), 0);
      const remaining = remainingDue(total, paid + pendingSum, refunded);
      assertPayableAmount(input.amount, remaining);
      assertTip(input.tip, total);
      // Frais de service plateforme : perçus avec le paiement qui solde la commande.
      const fee = pendingFee(reads.orderPayments.docs, reads.order, input.amount === remaining);
      const change = changeDue(input.amount + fee, input.tendered, input.tip);

      tx.set(paymentRef, {
        id: paymentRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        orderId: input.orderId,
        orderNumber: reads.order.get('displayNumber'),
        method: 'cash',
        amount: input.amount,
        tip: input.tip,
        fee,
        tendered: input.tendered ?? input.amount + input.tip + fee,
        change,
        currency: reads.order.get('currency'),
        status: 'succeeded',
        refundedAmount: 0,
        cashSessionId: session.id,
        createdBy: caller.uid,
        createdAt: FieldValue.serverTimestamp(),
        confirmedAt: FieldValue.serverTimestamp(),
      });
      const result = applyPaymentToOrder(tx, reads,
        { id: paymentRef.id, method: 'cash', amount: input.amount, change, tip: input.tip, fee }, caller.uid);
      writeAudit(tx, {
        companyId: input.companyId, action: 'payment.cash_recorded', actor: caller,
        targetType: 'payment', targetId: paymentRef.id,
        details: { orderId: input.orderId, amount: input.amount, change, tip: input.tip, fee },
      });
      return { paymentId: paymentRef.id, change, fee, ...result };
    });
  } catch (err) {
    return asHttps(err);
  }
}));

/**
 * Choix du connecteur pour un pays et un moyen de paiement : prestataire
 * simulé avec les émulateurs ; sinon l'agrégateur activé par le super
 * administrateur, raccordé, qui couvre ce pays et ce moyen.
 */
async function resolveConnector(
  country: string, method: ElectronicMethod, companyId: string, restaurantId: string,
): Promise<PaymentConnector> {
  // 1. Compte marchand du restaurant (Orange Money, Wave, MTN MoMo), raccordé et testé.
  const direct = await directConnectorFor(companyId, restaurantId, method);
  if (direct) return direct;
  if (isEmulator()) return simulatedProvider;
  if (!methodsForCountry(country).includes(method)) {
    throw new HttpsError('failed-precondition', 'Ce moyen de paiement n\'est pas disponible dans ce pays.');
  }
  const settings = providerSettingsFrom((await db.collection('platform').doc('settings').get()).get('payments.providers'));
  const chosen = chooseAggregator(country, method, settings, (a) => connectorReady(a.id));
  if (!chosen) throw new HttpsError('unavailable', 'Ce moyen de paiement n\'est pas encore activé. Encaissez en espèces.');
  return CONNECTORS[chosen.id];
}

const countryOf = (reads: { restaurant: FirebaseFirestore.DocumentSnapshot; company: FirebaseFirestore.DocumentSnapshot }) =>
  String(reads.restaurant.get('country') ?? reads.company.get('country') ?? '');

interface ElectronicStart {
  companyId: string;
  restaurantId: string;
  orderId: string;
  method: ElectronicMethod;
  phone?: string;
  idempotencyKey: string;
  /** null : le client paie tout le reste (frais de service inclus). */
  amount: number | null;
  tip: number;
  actor: { uid: string; claims?: unknown };
  /** Paiement lancé par le client lui-même (en ligne). */
  byCustomer: boolean;
  lang: Parameters<typeof translateMessage>[0];
}

/**
 * Demande de paiement électronique (mobile money ou carte). Le paiement reste
 * « en attente » jusqu'à la notification vérifiée du prestataire.
 */
async function startElectronicPayment(input: ElectronicStart) {
  let phone: string | null = null;
  if (!isCard(input.method)) {
    try {
      phone = normalizePhone(input.phone ?? '');
    } catch (err) {
      return asHttps(err);
    }
  }
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const paymentRef = restaurantRef.collection('payments').doc(input.idempotencyKey);

  // Pays de l'établissement : choisit le prestataire avant toute écriture.
  const pre = await db.runTransaction((tx) => readSettlement(tx, input.companyId, input.restaurantId, input.orderId));
  if (input.byCustomer && pre.order.get('customerUid') !== input.actor.uid) {
    throw new HttpsError('permission-denied', 'Cette commande ne vous appartient pas.');
  }
  const country = countryOf(pre);
  const connector = await resolveConnector(country, input.method, input.companyId, input.restaurantId);

  let created: { currency: string; charged: number; orderNumber: string } | null = null;
  try {
    created = await db.runTransaction(async (tx) => {
      const existing = await tx.get(paymentRef);
      if (existing.exists) return null;
      const reads = await readSettlement(tx, input.companyId, input.restaurantId, input.orderId);
      // À la caisse : session ouverte obligatoire. En ligne : rattachée si ouverte.
      let sessionId: string | null = null;
      if (input.byCustomer) {
        const state = await tx.get(restaurantRef.collection('cash_state').doc('main'));
        sessionId = state.exists && state.get('openSessionId') ? String(state.get('openSessionId')) : null;
      } else {
        sessionId = (await readOpenSession(tx, restaurantRef)).id;
      }
      if (reads.order.get('status') === 'cancelled') throw new PaymentError('Cette commande est annulée.');
      const { total, paid, refunded } = orderAmounts(reads.order);
      // Les paiements déjà en attente comptent aussi : on ne demande pas deux fois la même somme.
      const pendingSum = reads.orderPayments.docs
        .filter((d) => d.get('status') === 'pending')
        .reduce((sum, d) => sum + Number(d.get('amount')), 0);
      const remaining = remainingDue(total, paid + pendingSum, refunded);
      const amount = input.amount ?? remaining;
      if (amount <= 0) throw new PaymentError('Cette commande est déjà réglée.');
      assertPayableAmount(amount, remaining);
      assertTip(input.tip, total);
      const fee = pendingFee(reads.orderPayments.docs, reads.order, amount === remaining);
      const currency = String(reads.order.get('currency'));
      tx.set(paymentRef, {
        id: paymentRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        orderId: input.orderId,
        orderNumber: reads.order.get('displayNumber'),
        method: input.method,
        amount,
        tip: input.tip,
        fee,
        // Somme prélevée : addition + pourboire + frais de service.
        chargedAmount: amount + input.tip + fee,
        change: 0,
        currency,
        // Minimisation : 4 derniers chiffres en clair, numéro complet chiffré.
        phoneMasked: phone ? `••••${phone.slice(-4)}` : null,
        phoneEnc: phone ? encryptText(phone, `payment/${paymentRef.id}:phone`) : null,
        provider: connector.id,
        // Compte marchand du restaurant : l'argent arrive directement chez lui.
        directAccount: connector.id.startsWith('direct:'),
        providerRef: null,
        checkoutUrl: null,
        channel: input.byCustomer ? 'online' : 'counter',
        status: 'pending',
        refundedAmount: 0,
        cashSessionId: sessionId,
        createdBy: input.actor.uid,
        createdAt: FieldValue.serverTimestamp(),
      });
      writeAudit(tx, {
        companyId: input.companyId,
        action: input.byCustomer ? 'payment.online_initiated' : 'payment.mobile_initiated',
        actor: input.actor as Parameters<typeof writeAudit>[1]['actor'],
        targetType: 'payment', targetId: paymentRef.id,
        details: { orderId: input.orderId, amount, tip: input.tip, method: input.method, provider: connector.id },
      });
      return { currency, charged: amount + input.tip + fee, orderNumber: String(reads.order.get('displayNumber') ?? '') };
    });
  } catch (err) {
    return asHttps(err);
  }

  if (!created) {
    const snap = await paymentRef.get();
    return { paymentId: paymentRef.id, status: snap.get('status'), checkoutUrl: snap.get('checkoutUrl') ?? null, duplicate: true };
  }

  try {
    const res = await connector.initiate({
      paymentId: paymentRef.id, companyId: input.companyId, restaurantId: input.restaurantId,
      amount: created.charged, currency: created.currency, country, method: input.method, phone,
      description: `Commande ${created.orderNumber}`,
    });
    const meta = (res as { meta?: Record<string, string> }).meta;
    await paymentRef.update({
      providerRef: res.providerRef, checkoutUrl: res.checkoutUrl ?? null, updatedAt: FieldValue.serverTimestamp(),
      ...(meta && Object.keys(meta).length > 0
        ? { providerMetaEnc: encryptJson(meta, `payment/${paymentRef.id}:meta`) } : {}),
    });
    return {
      paymentId: paymentRef.id,
      status: 'pending',
      provider: connector.id,
      checkoutUrl: res.checkoutUrl ?? null,
      simulated: connector.id === 'simulated',
      instructions: translateMessage(input.lang, res.instructions),
    };
  } catch (err) {
    await paymentRef.update({ status: 'failed', failureReason: 'provider_unreachable', updatedAt: FieldValue.serverTimestamp() });
    if (err instanceof OperatorError) throw new HttpsError('unavailable', err.message);
    if (err instanceof ConnectorNotReadyError) {
      throw new HttpsError('unavailable', 'Ce moyen de paiement n\'est pas encore activé. Encaissez en espèces.');
    }
    throw new HttpsError('unavailable', 'Le prestataire n\'a pas répondu. Le paiement est annulé, réessayez.');
  }
}

/** $1 — Caisse : paiement mobile money ou carte bancaire (page sécurisée). */
export const initiateMobilePayment = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(initiateMobilePaymentSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  return startElectronicPayment({
    ...input, amount: input.amount, actor: caller, byCustomer: false, lang: languageOf(request.data),
  });
}));

/** Client : payer en ligne sa commande (mobile money ou carte). */
export const initiateOnlinePayment = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const input = parseInput(initiateOnlinePaymentSchema, request.data);
  return startElectronicPayment({
    ...input, amount: null, tip: 0, actor: { uid: request.auth.uid }, byCustomer: true, lang: languageOf(request.data),
  });
}));

/** Moyens de paiement électroniques proposés dans le pays d'un établissement. */
export const paymentOptions = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const input = parseInput(paymentOptionsSchema, request.data);
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const [company, restaurant, settingsSnap] = await Promise.all([
    db.collection('companies').doc(input.companyId).get(), restaurantRef.get(), db.collection('platform').doc('settings').get(),
  ]);
  if (!restaurant.exists) throw new HttpsError('not-found', 'Établissement introuvable.');
  const country = countryOf({ restaurant, company });
  const settings = providerSettingsFrom(settingsSnap.get('payments.providers'));
  const direct = await readyDirectMethods(input.companyId, input.restaurantId);
  const methods = methodsForCountry(country).map((m) => {
    const provider = isEmulator() ? null : chooseAggregator(country, m, settings, (a) => connectorReady(a.id));
    return {
      id: m,
      kind: isCard(m) ? 'card' : 'mobile',
      label: METHOD_LABELS[m],
      active: direct.has(m) || isEmulator() || provider !== null,
      provider: direct.has(m) ? `direct:${m}` : isEmulator() ? 'simulated' : provider?.id ?? null,
    };
  });
  return { country, simulated: isEmulator(), methods };
}));

/**
 * Traitement d'une notification du prestataire, après vérification de la
 * signature. Idempotent : une notification reçue deux fois n'encaisse qu'une fois.
 */
export async function processProviderNotification(rawBody: string, signature: string | undefined) {
  if (!verifySignature(webhookSecret(), rawBody, signature)) {
    return { httpStatus: 401, body: { error: 'Signature invalide.' } };
  }
  let parsed;
  try {
    parsed = providerNotificationSchema.parse(JSON.parse(rawBody));
  } catch {
    return { httpStatus: 400, body: { error: 'Notification illisible.' } };
  }
  return applyNotification(parsed, null);
}

/**
 * Applique une notification vérifiée (prestataire simulé, point générique
 * ou connecteur d'agrégateur). Idempotent.
 */
export async function applyNotification(n: NormalizedNotification, rawPayload: unknown) {
  const restaurantRef = restaurantRefOf(n.companyId, n.restaurantId);
  const paymentRef = restaurantRef.collection('payments').doc(n.paymentId);

  const outcome = await db.runTransaction(async (tx) => {
    const payment = await tx.get(paymentRef);
    if (!payment.exists) return { httpStatus: 404, body: { error: 'Paiement inconnu.' } };
    if (payment.get('status') !== 'pending') {
      return { httpStatus: 200, body: { status: payment.get('status'), duplicate: true } };
    }
    const charged = Number(payment.get('chargedAmount') ?? payment.get('amount'));
    if (payment.get('providerRef') !== n.providerRef || charged !== n.amount) {
      return { httpStatus: 409, body: { error: 'La notification ne correspond pas au paiement.' } };
    }
    const reads = await readSettlement(tx, n.companyId, n.restaurantId, String(payment.get('orderId')));
    const actor = { uid: `provider:${payment.get('provider')}` };
    if (n.status === 'failed') {
      tx.update(paymentRef, { status: 'failed', failedAt: FieldValue.serverTimestamp() });
      writeAudit(tx, { companyId: n.companyId, action: 'payment.mobile_failed', actor, targetType: 'payment', targetId: paymentRef.id });
      return { httpStatus: 200, body: { status: 'failed' } };
    }
    tx.update(paymentRef, {
      status: 'succeeded',
      confirmedAt: FieldValue.serverTimestamp(),
      // Réponse brute du prestataire : conservée chiffrée (preuve en cas de litige).
      ...(rawPayload ? { providerPayloadEnc: encryptJson(rawPayload, `payment/${paymentRef.id}:provider`) } : {}),
    });
    const tip = Number(payment.get('tip') ?? 0);
    const fee = Number(payment.get('fee') ?? 0);
    const result = applyPaymentToOrder(tx, reads,
      { id: paymentRef.id, method: String(payment.get('method')), amount: n.amount - tip - fee, tip, fee }, actor.uid);
    writeAudit(tx, {
      companyId: n.companyId, action: 'payment.mobile_confirmed', actor, targetType: 'payment', targetId: paymentRef.id,
      details: { orderId: payment.get('orderId'), amount: n.amount - tip - fee, tip, fee },
    });
    return { httpStatus: 200, body: { status: 'succeeded', ...result } };
  });
  return outcome;
}

/** Point d'entrée HTTP appelé par le prestataire (Orange Money, MTN MoMo…). */
export const paymentWebhook = onRequest({ secrets: [dataEncryptionKey] }, async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).send('Méthode non autorisée');
    return;
  }
  const rawBody = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body);
  const out = await processProviderNotification(rawBody, req.get('x-signature') ?? undefined);
  res.status(out.httpStatus).json(out.body);
});

/**
 * Notifications des agrégateurs : …/paymentProviderWebhook/<prestataire>
 * (ex. /cinetpay). Le connecteur vérifie la signature et traduit le message.
 */
export const paymentProviderWebhook = onRequest({ secrets: [dataEncryptionKey] }, async (req, res) => {
  if (req.method !== 'POST') {
    res.status(405).send('Méthode non autorisée');
    return;
  }
  const parts = req.path.replace(/^\/+|\/+$/g, '').split('/');
  const id = parts[0];
  const rawDirect = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body);
  // Comptes marchands des restaurants : /<opérateur>/<entreprise>/<établissement>[/<paiement>]
  if (providerForMethod(id) && parts.length >= 3) {
    const headersDirect = Object.fromEntries(Object.entries(req.headers).map(([k, v]) => [k, Array.isArray(v) ? v[0] : v]));
    const out = await handleDirectNotification(parts[1], parts[2], parts[3], headersDirect, rawDirect);
    res.status(out.httpStatus).json(out.body);
    return;
  }
  const connector = CONNECTORS[id];
  if (!connector || !connectorReady(id)) {
    res.status(404).json({ error: 'Prestataire inconnu ou non raccordé.' });
    return;
  }
  const rawBody = req.rawBody ? req.rawBody.toString('utf8') : JSON.stringify(req.body);
  const headers = Object.fromEntries(Object.entries(req.headers).map(([k, v]) => [k, Array.isArray(v) ? v[0] : v]));
  const n = await connector.parseNotification(headers, rawBody);
  if (!n) {
    res.status(401).json({ error: 'Notification non vérifiée.' });
    return;
  }
  let payload: unknown = rawBody;
  try {
    payload = JSON.parse(rawBody);
  } catch {
    // corps non JSON : conservé tel quel (chiffré)
  }
  const out = await applyNotification(n, payload);
  res.status(out.httpStatus).json(out.body);
});

/**
 * Émulateur uniquement — joue le rôle du prestataire : fabrique une
 * notification signée et la fait passer par le MÊME traitement que le webhook.
 */
export const simulateMobilePayment = onCall(callableOptions, localized(async (request) => {
  if (!isEmulator()) throw new HttpsError('permission-denied', 'Simulation disponible uniquement en développement.');
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const input = parseInput(simulateMobilePaymentSchema, request.data);
  const payment = await restaurantRefOf(input.companyId, input.restaurantId).collection('payments').doc(input.paymentId).get();
  if (!payment.exists) throw new HttpsError('not-found', 'Paiement introuvable.');
  // Le caissier, ou le client qui paie en ligne sa propre commande.
  const ownOnline = payment.get('channel') === 'online' && payment.get('createdBy') === request.auth.uid;
  if (!ownOnline) {
    const caller = requireCaller(request);
    enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  }
  const rawBody = JSON.stringify({
    companyId: input.companyId,
    restaurantId: input.restaurantId,
    paymentId: input.paymentId,
    providerRef: payment.get('providerRef'),
    status: input.outcome,
    amount: Number(payment.get('chargedAmount') ?? payment.get('amount')),
  });
  const out = await processProviderNotification(rawBody, signPayload(webhookSecret(), rawBody));
  if (out.httpStatus !== 200) throw new HttpsError('failed-precondition', String((out.body as { error?: string }).error));
  return out.body;
}));

/** Part de frais de service plateforme à percevoir avec ce paiement. */
function pendingFee(
  payments: FirebaseFirestore.QueryDocumentSnapshot[], order: FirebaseFirestore.DocumentSnapshot, settlesOrder: boolean,
): number {
  return feeForPayment({
    settlesOrder,
    feeTotal: Number(order.get('platformFee') ?? 0),
    feePaid: Number(order.get('platformFeePaid') ?? 0),
    feePending: payments.filter((d) => d.get('status') === 'pending').reduce((t, d) => t + Number(d.get('fee') ?? 0), 0),
  });
}

// ---------------------------------------------------------------------------
// Super administrateur : raccordements des prestataires de paiement
// ---------------------------------------------------------------------------
function requirePlatformAdmin(request: Parameters<typeof requireCaller>[0]) {
  const caller = requireCaller(request);
  if (caller.claims.role !== 'super_admin') {
    throw new HttpsError('permission-denied', 'Réservé au super administrateur de la plateforme.');
  }
  return caller;
}

/** Catalogue par pays et état de chaque raccordement (accès, code, activation). */
export const paymentProvidersStatus = onCall(callableOptions, localized(async (request) => {
  requirePlatformAdmin(request);
  const settings = providerSettingsFrom((await db.collection('platform').doc('settings').get()).get('payments.providers'));
  return {
    simulated: isEmulator(),
    providers: AGGREGATORS.map((a) => ({
      id: a.id,
      name: a.name,
      website: a.website,
      countries: Object.keys(a.coverage),
      coverage: a.coverage,
      credentials: a.credentials.map((k) => ({ name: k, present: Boolean(process.env[k]) })),
      status: connectorStatus(a.id),
      enabled: settings[a.id].enabled,
      mode: settings[a.id].mode,
    })),
    countries: Object.keys(COUNTRY_WALLETS).map((c) => ({
      country: c,
      wallets: COUNTRY_WALLETS[c],
      methods: methodsForCountry(c),
      active: methodsForCountry(c).filter((m) => chooseAggregator(c, m, settings, (a) => connectorReady(a.id)) !== null),
    })),
  };
}));

export const savePaymentProviders = onCall(callableOptions, localized(async (request) => {
  const caller = requirePlatformAdmin(request);
  const input = parseInput(savePaymentProvidersSchema, request.data);
  const clean = providerSettingsFrom(input.providers);
  const batch = db.batch();
  batch.set(db.collection('platform').doc('settings'), { payments: { providers: clean } }, { merge: true });
  writeAudit(batch, {
    companyId: 'platform', action: 'platform.payment_providers_saved', actor: caller,
    targetType: 'platform', targetId: 'settings', details: { providers: clean },
  });
  await batch.commit();
  return { providers: clean };
}));

// ---------------------------------------------------------------------------
// Comptes marchands des restaurants : notifications et vérification
// ---------------------------------------------------------------------------
async function settleDirect(c: string, r: string, payment: FirebaseFirestore.DocumentSnapshot, rawPayload: unknown) {
  const found = await directPaymentState(c, r, payment);
  if (!found) return { httpStatus: 404, body: { error: 'Paiement inconnu.' } };
  if (found.state === 'pending') return { httpStatus: 200, body: { status: 'pending' } };
  return applyNotification({
    companyId: c, restaurantId: r, paymentId: payment.id,
    providerRef: found.check.providerRef, status: found.state, amount: found.check.amount,
  }, rawPayload);
}

async function handleDirectNotification(
  c: string, r: string, paymentIdFromPath: string | undefined, headers: Record<string, string | undefined>, rawBody: string,
) {
  let body: Record<string, unknown> = {};
  try {
    body = JSON.parse(rawBody) as Record<string, unknown>;
  } catch {
    // corps non JSON : seule la vérification de statut fera foi
  }
  // Wave transmet la référence du paiement dans l'événement.
  const data = (body.data ?? {}) as Record<string, unknown>;
  const paymentId = paymentIdFromPath ?? (typeof data.client_reference === 'string' ? data.client_reference : '');
  if (!paymentId) return { httpStatus: 400, body: { error: 'Paiement non précisé.' } };
  const payment = await restaurantRefOf(c, r).collection('payments').doc(paymentId).get();
  if (!payment.exists || payment.get('directAccount') !== true) return { httpStatus: 404, body: { error: 'Paiement inconnu.' } };
  const found = await directPaymentState(c, r, payment).catch(() => null);
  if (!found) return { httpStatus: 404, body: { error: 'Paiement inconnu.' } };
  if (!(await found.connector.verifyWebhook(headers, rawBody, found.check))) {
    return { httpStatus: 401, body: { error: 'Notification non vérifiée.' } };
  }
  if (found.state === 'pending') return { httpStatus: 200, body: { status: 'pending' } };
  return applyNotification({
    companyId: c, restaurantId: r, paymentId,
    providerRef: found.check.providerRef, status: found.state, amount: found.check.amount,
  }, body);
}

/**
 * Caisse ou client : « Vérifier le paiement » auprès de l'opérateur (utile si
 * la notification n'est pas arrivée).
 */
export const checkPaymentStatus = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const input = parseInput(checkPaymentStatusSchema, request.data);
  const payment = await restaurantRefOf(input.companyId, input.restaurantId).collection('payments').doc(input.paymentId).get();
  if (!payment.exists) throw new HttpsError('not-found', 'Paiement introuvable.');
  const own = payment.get('channel') === 'online' && payment.get('createdBy') === request.auth.uid;
  if (!own) {
    const caller = requireCaller(request);
    enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, CASH_ROLES));
  }
  if (payment.get('status') !== 'pending') return { status: payment.get('status') };
  if (payment.get('directAccount') !== true) return { status: 'pending' };
  try {
    const out = await settleDirect(input.companyId, input.restaurantId, payment, null);
    return { status: (out.body as { status?: string }).status ?? 'pending' };
  } catch (err) {
    throw new HttpsError('unavailable', err instanceof OperatorError ? err.message : 'Opérateur injoignable, réessayez.');
  }
}));
