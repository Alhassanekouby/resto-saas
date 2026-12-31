/**
 * Connecteurs DIRECTS vers les opérateurs, avec le compte marchand du
 * restaurant : Orange Money (Web Payment), Wave (Checkout), MTN MoMo
 * (Collection). Écrits d'après les documentations publiques des opérateurs ;
 * chaque raccordement se valide d'abord en mode test (bouton « Tester » du
 * back-office, puis un petit paiement réel).
 *
 * Sécurité :
 * - un paiement n'est réussi qu'après confirmation par l'API de l'opérateur
 *   (vérification de statut) ou une notification signée ;
 * - les clés restent côté serveur, chiffrées au repos.
 */
import { createHash, createHmac, randomUUID, timingSafeEqual } from 'crypto';
import { DirectProvider, AccountMode, msisdn } from '../domain/merchantAccounts';
import { InitiateRequest, InitiateResult, PaymentConnector } from './provider';

export interface DirectContext {
  companyId: string;
  restaurantId: string;
  mode: AccountMode;
  fields: Record<string, string>;
  /** Adresse de base des notifications (…/paymentProviderWebhook). */
  webhookBase: string;
  /** Page de suivi de commande du client (retour après paiement). */
  returnBase: string;
}

export type PaymentState = 'succeeded' | 'failed' | 'pending';

export interface DirectInitiateResult extends InitiateResult {
  /** Données de vérification, conservées chiffrées sur le paiement. */
  meta: Record<string, string>;
}

export interface PaymentForCheck {
  id: string;
  providerRef: string;
  amount: number;
  meta: Record<string, string>;
}

export interface DirectConnector extends PaymentConnector {
  initiate(req: InitiateRequest): Promise<DirectInitiateResult>;
  /** Vérifie les accès (bouton « Tester la connexion »). */
  test(): Promise<{ ok: boolean; message: string }>;
  /** Statut réel du paiement auprès de l'opérateur. */
  checkStatus(p: PaymentForCheck): Promise<PaymentState>;
  /** Notification : authentique et liée à CE paiement ? (sinon false). */
  verifyWebhook(headers: Record<string, string | undefined>, rawBody: string, p: PaymentForCheck): Promise<boolean>;
}

export class OperatorError extends Error {}

const sha256 = (s: string) => createHash('sha256').update(s).digest('hex');

async function call(url: string, init: RequestInit, what: string): Promise<{ status: number; body: Record<string, unknown> }> {
  let res: Response;
  try {
    res = await fetch(url, { ...init, signal: AbortSignal.timeout(20_000) });
  } catch {
    throw new OperatorError(`${what} : opérateur injoignable.`);
  }
  const text = await res.text();
  let body: Record<string, unknown> = {};
  try {
    body = text ? JSON.parse(text) as Record<string, unknown> : {};
  } catch {
    body = { raw: text.slice(0, 300) };
  }
  return { status: res.status, body };
}

function webhookUrl(ctx: DirectContext, provider: DirectProvider, paymentId?: string): string {
  return [ctx.webhookBase, provider, ctx.companyId, ctx.restaurantId, ...(paymentId ? [paymentId] : [])].join('/');
}

function returnUrl(ctx: DirectContext): string {
  return `${ctx.returnBase}/?c=${encodeURIComponent(ctx.companyId)}&r=${encodeURIComponent(ctx.restaurantId)}`;
}

// ---------------------------------------------------------------------------
// Orange Money — Web Payment
// ---------------------------------------------------------------------------
function orangeConnector(ctx: DirectContext): DirectConnector {
  const base = 'https://api.orange.com';
  const sandbox = ctx.mode === 'sandbox';
  async function token(): Promise<string> {
    const basic = Buffer.from(`${ctx.fields.clientId}:${ctx.fields.clientSecret}`).toString('base64');
    const r = await call(`${base}/oauth/v3/token`, {
      method: 'POST',
      headers: { Authorization: `Basic ${basic}`, 'Content-Type': 'application/x-www-form-urlencoded', Accept: 'application/json' },
      body: 'grant_type=client_credentials',
    }, 'Orange Money (jeton)');
    const t = r.body.access_token;
    if (r.status !== 200 || typeof t !== 'string') throw new OperatorError('Orange Money : identifiants refusés (Client ID / secret).');
    return t;
  }
  // En test, Orange utilise le chemin « dev » et la devise fictive « OUV ».
  const pathFor = (country: string) => (sandbox ? 'dev' : country.toLowerCase());
  const orderIdFor = (paymentId: string) => sha256(paymentId).slice(0, 24);

  return {
    id: 'direct:orange_money',
    name: 'Orange Money',
    implemented: true,
    hasCredentials: () => Boolean(ctx.fields.clientId && ctx.fields.clientSecret && ctx.fields.merchantKey),
    async test() {
      await token();
      return { ok: true, message: 'Connexion à Orange Money réussie.' };
    },
    async initiate(req) {
      const t = await token();
      const orderId = orderIdFor(req.paymentId);
      const r = await call(`${base}/orange-money-webpay/${pathFor(req.country)}/v1/webpayment`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify({
          merchant_key: ctx.fields.merchantKey,
          currency: sandbox ? 'OUV' : req.currency,
          order_id: orderId,
          amount: req.amount,
          return_url: returnUrl(ctx),
          cancel_url: returnUrl(ctx),
          notif_url: webhookUrl(ctx, 'orange_money', req.paymentId),
          lang: 'fr',
          reference: req.description.slice(0, 30),
        }),
      }, 'Orange Money (paiement)');
      const payToken = r.body.pay_token;
      const url = r.body.payment_url;
      const notifToken = r.body.notif_token;
      if (r.status >= 300 || typeof payToken !== 'string' || typeof url !== 'string') {
        throw new OperatorError(`Orange Money a refusé le paiement (${String(r.body.message ?? r.status)}).`);
      }
      return {
        providerRef: orderId,
        checkoutUrl: url,
        instructions: 'Le client valide le paiement Orange Money sur la page sécurisée (code reçu par SMS).',
        meta: { payToken, notifTokenHash: typeof notifToken === 'string' ? sha256(notifToken) : '', country: req.country },
      };
    },
    async checkStatus(p) {
      const t = await token();
      const r = await call(`${base}/orange-money-webpay/${pathFor(p.meta.country ?? '')}/v1/transactionstatus`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${t}`, 'Content-Type': 'application/json', Accept: 'application/json' },
        body: JSON.stringify({ order_id: p.providerRef, amount: p.amount, pay_token: p.meta.payToken }),
      }, 'Orange Money (statut)');
      const s = String(r.body.status ?? '').toUpperCase();
      if (s === 'SUCCESS') return 'succeeded';
      if (s === 'FAILED' || s === 'EXPIRED' || s === 'CANCELLED') return 'failed';
      return 'pending';
    },
    async verifyWebhook(_headers, rawBody, p) {
      // Orange renvoie le « notif_token » remis à la création : on compare son empreinte.
      try {
        const body = JSON.parse(rawBody) as { notif_token?: string };
        return Boolean(body.notif_token && p.meta.notifTokenHash && sha256(body.notif_token) === p.meta.notifTokenHash);
      } catch {
        return false;
      }
    },
    async parseNotification() {
      return null;
    },
  };
}

// ---------------------------------------------------------------------------
// Wave — Checkout API
// ---------------------------------------------------------------------------
function waveConnector(ctx: DirectContext): DirectConnector {
  const base = 'https://api.wave.com';
  const auth = { Authorization: `Bearer ${ctx.fields.apiKey}` };
  return {
    id: 'direct:wave',
    name: 'Wave',
    implemented: true,
    hasCredentials: () => Boolean(ctx.fields.apiKey && ctx.fields.webhookSecret),
    async test() {
      const r = await call(`${base}/v1/balance`, { headers: auth }, 'Wave');
      if (r.status === 200) return { ok: true, message: 'Connexion à Wave réussie.' };
      if (r.status === 403) return { ok: true, message: 'Clé Wave valide (sans accès au solde, ce qui suffit pour encaisser).' };
      return { ok: false, message: 'Wave a refusé la clé API.' };
    },
    async initiate(req) {
      const r = await call(`${base}/v1/checkout/sessions`, {
        method: 'POST',
        headers: { ...auth, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          amount: String(req.amount),
          currency: req.currency,
          client_reference: req.paymentId,
          success_url: returnUrl(ctx),
          error_url: returnUrl(ctx),
        }),
      }, 'Wave (paiement)');
      const id = r.body.id;
      const url = r.body.wave_launch_url;
      if (r.status >= 300 || typeof id !== 'string' || typeof url !== 'string') {
        throw new OperatorError(`Wave a refusé le paiement (${String(r.body.message ?? r.body.code ?? r.status)}).`);
      }
      return {
        providerRef: id,
        checkoutUrl: url,
        instructions: 'Le client scanne le QR code ou ouvre le lien Wave pour payer.',
        meta: {},
      };
    },
    async checkStatus(p) {
      const r = await call(`${base}/v1/checkout/sessions/${encodeURIComponent(p.providerRef)}`, { headers: auth }, 'Wave (statut)');
      const pay = String(r.body.payment_status ?? '');
      const checkout = String(r.body.checkout_status ?? '');
      if (pay === 'succeeded') return 'succeeded';
      if (checkout === 'expired' || pay === 'cancelled') return 'failed';
      return 'pending';
    },
    async verifyWebhook(headers, rawBody) {
      // En-tête « Wave-Signature: t=<horodatage>,v1=<HMAC-SHA256(secret, t + corps)> ».
      const header = headers['wave-signature'] ?? '';
      const parts = Object.fromEntries(header.split(',').map((kv) => kv.split('=') as [string, string]));
      const t = parts.t;
      const v1 = parts.v1;
      if (!t || !v1) return false;
      if (Math.abs(Date.now() / 1000 - Number(t)) > 600) return false; // rejeu
      const expected = createHmac('sha256', ctx.fields.webhookSecret).update(t + rawBody).digest('hex');
      const a = Buffer.from(expected);
      const b = Buffer.from(v1);
      return a.length === b.length && timingSafeEqual(a, b);
    },
    async parseNotification() {
      return null;
    },
  };
}

// ---------------------------------------------------------------------------
// MTN MoMo — Collection (Request to Pay)
// ---------------------------------------------------------------------------
function mtnConnector(ctx: DirectContext): DirectConnector {
  const sandbox = ctx.mode === 'sandbox';
  const base = sandbox ? 'https://sandbox.momodeveloper.mtn.com' : 'https://proxy.momoapi.mtn.com';
  const env = ctx.fields.targetEnvironment || (sandbox ? 'sandbox' : '');
  const sub = { 'Ocp-Apim-Subscription-Key': ctx.fields.subscriptionKey };
  async function token(): Promise<string> {
    const basic = Buffer.from(`${ctx.fields.apiUser}:${ctx.fields.apiKey}`).toString('base64');
    const r = await call(`${base}/collection/token/`, {
      method: 'POST', headers: { ...sub, Authorization: `Basic ${basic}` },
    }, 'MTN MoMo (jeton)');
    const t = r.body.access_token;
    if (r.status !== 200 || typeof t !== 'string') throw new OperatorError('MTN MoMo : accès refusés (clé, API user ou API key).');
    return t;
  }
  return {
    id: 'direct:mtn_momo',
    name: 'MTN MoMo',
    implemented: true,
    hasCredentials: () => Boolean(ctx.fields.subscriptionKey && ctx.fields.apiUser && ctx.fields.apiKey && env),
    async test() {
      await token();
      return { ok: true, message: 'Connexion à MTN MoMo réussie.' };
    },
    async initiate(req) {
      if (!req.phone) throw new OperatorError('Numéro MTN MoMo du client requis.');
      const t = await token();
      const ref = randomUUID();
      const callback = webhookUrl(ctx, 'mtn_momo', req.paymentId);
      const r = await call(`${base}/collection/v1_0/requesttopay`, {
        method: 'POST',
        headers: {
          ...sub,
          Authorization: `Bearer ${t}`,
          'X-Reference-Id': ref,
          'X-Target-Environment': env,
          'Content-Type': 'application/json',
          ...(callback.startsWith('https://') && !sandbox ? { 'X-Callback-Url': callback } : {}),
        },
        body: JSON.stringify({
          amount: String(req.amount),
          currency: sandbox ? 'EUR' : req.currency,
          externalId: req.paymentId.slice(0, 50),
          payer: { partyIdType: 'MSISDN', partyId: msisdn(req.phone) },
          payerMessage: req.description.slice(0, 160),
          payeeNote: req.description.slice(0, 160),
        }),
      }, 'MTN MoMo (paiement)');
      if (r.status !== 202) throw new OperatorError(`MTN MoMo a refusé la demande (${String(r.body.message ?? r.status)}).`);
      return {
        providerRef: ref,
        checkoutUrl: null,
        instructions: 'Le client reçoit une demande sur son téléphone et la valide avec son code MoMo.',
        meta: {},
      };
    },
    async checkStatus(p) {
      const t = await token();
      const r = await call(`${base}/collection/v1_0/requesttopay/${encodeURIComponent(p.providerRef)}`, {
        headers: { ...sub, Authorization: `Bearer ${t}`, 'X-Target-Environment': env },
      }, 'MTN MoMo (statut)');
      const s = String(r.body.status ?? '').toUpperCase();
      if (s === 'SUCCESSFUL') return 'succeeded';
      if (s === 'FAILED' || s === 'REJECTED' || s === 'TIMEOUT') return 'failed';
      return 'pending';
    },
    // MTN ne signe pas ses rappels : on ne croit que la vérification de statut.
    async verifyWebhook() {
      return true;
    },
    async parseNotification() {
      return null;
    },
  };
}

export function directConnector(provider: DirectProvider, ctx: DirectContext): DirectConnector {
  switch (provider) {
    case 'orange_money': return orangeConnector(ctx);
    case 'wave': return waveConnector(ctx);
    case 'mtn_momo': return mtnConnector(ctx);
  }
}
