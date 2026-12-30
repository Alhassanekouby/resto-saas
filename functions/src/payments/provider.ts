/**
 * $1 — Raccordement aux prestataires de paiement (agrégateurs mobile money
 * et cartes bancaires).
 *
 * - Émulateurs : prestataire SIMULÉ pour tous les moyens (aucun argent déplacé).
 * - En ligne : un connecteur par agrégateur (CinetPay, FedaPay, PayDunya,
 *   Paystack, Flutterwave). Chaque connecteur est PRÉPARÉ : il sera actif dès
 *   que (1) son code d'appel est finalisé avec la documentation remise à
 *   l'ouverture du compte marchand, (2) ses accès sont déposés dans Secret
 *   Manager / functions/.env.<projet>, (3) le super administrateur l'active.
 *
 * Règle d'or : un paiement n'est JAMAIS considéré comme réussi sur la parole
 * de l'application. Seule une notification vérifiée du prestataire (webhook)
 * le confirme. Les cartes sont saisies sur la page hébergée du prestataire.
 */
import { AggregatorDef, AGGREGATORS, ElectronicMethod, METHOD_LABELS, isCard } from '../domain/paymentCatalog';

export interface InitiateRequest {
  paymentId: string;
  companyId: string;
  restaurantId: string;
  amount: number;
  currency: string;
  country: string;
  method: ElectronicMethod;
  /** Numéro mobile money (absent pour une carte). */
  phone: string | null;
  description: string;
}

export interface InitiateResult {
  providerRef: string;
  /** Message à afficher (ex. « Le client valide sur son téléphone »). */
  instructions: string;
  /** Page de paiement hébergée (carte, ou mobile money avec redirection). */
  checkoutUrl?: string | null;
}

/** Notification d'un prestataire, une fois vérifiée et traduite. */
export interface NormalizedNotification {
  companyId: string;
  restaurantId: string;
  paymentId: string;
  providerRef: string;
  status: 'succeeded' | 'failed';
  amount: number;
}

export interface PaymentConnector {
  readonly id: string;
  readonly name: string;
  /** Code d'appel finalisé (sinon : raccordement préparé, en attente). */
  readonly implemented: boolean;
  /** Accès présents dans l'environnement. */
  hasCredentials(): boolean;
  initiate(req: InitiateRequest): Promise<InitiateResult>;
  /** Vérifie la notification (signature) et la traduit ; null si invalide. */
  parseNotification(headers: Record<string, string | undefined>, rawBody: string): Promise<NormalizedNotification | null>;
}

/** Compatibilité : ancien nom de l'interface. */
export type MobileMoneyProvider = PaymentConnector;

export class ConnectorNotReadyError extends Error {}

export function isEmulator(): boolean {
  return process.env.FUNCTIONS_EMULATOR === 'true';
}

/** Prestataire simulé : ne contacte personne, ne déplace aucun argent. */
export const simulatedProvider: PaymentConnector = {
  id: 'simulated',
  name: 'Simulation',
  implemented: true,
  hasCredentials: () => true,
  async initiate(req) {
    return {
      providerRef: `sim_${req.paymentId}`,
      instructions: isCard(req.method)
        ? 'Simulation : le client paierait par carte sur la page sécurisée du prestataire. Validez ou refusez le paiement.'
        : 'Simulation : validez ou refusez le paiement depuis l\'écran caisse.',
      checkoutUrl: null,
    };
  },
  async parseNotification() {
    return null; // les notifications simulées passent par simulateMobilePayment
  },
};

/**
 * Connecteur préparé pour un agrégateur : structure, accès attendus et
 * point de notification sont en place ; les deux méthodes ci-dessous sont à
 * compléter avec la documentation du prestataire (endpoints, signature).
 */
function preparedConnector(def: AggregatorDef): PaymentConnector {
  return {
    id: def.id,
    name: def.name,
    implemented: false,
    hasCredentials: () => def.credentials.every((k) => Boolean(process.env[k])),
    async initiate(req) {
      // À FAIRE au raccordement :
      //  1. appeler l'API « initialisation de paiement » de l'agrégateur avec
      //     req.amount, req.currency, req.paymentId (référence unique),
      //     req.phone (mobile money) ou sans téléphone (carte), et l'URL de
      //     notification : <URL de paymentProviderWebhook>/<id du prestataire> ;
      //  2. renvoyer { providerRef, checkoutUrl, instructions }.
      throw new ConnectorNotReadyError(
        `Raccordement ${def.name} préparé : à finaliser avec les accès du prestataire (${METHOD_LABELS[req.method]}).`);
    },
    async parseNotification() {
      // À FAIRE au raccordement : vérifier la signature du prestataire (clé
      // secrète), puis traduire le corps en NormalizedNotification. Tant que
      // ce n'est pas fait, toute notification est refusée.
      return null;
    },
  };
}

export const CONNECTORS: Record<string, PaymentConnector> = Object.fromEntries(
  AGGREGATORS.map((a) => [a.id, preparedConnector(a)]),
);

/** Un connecteur est utilisable s'il est finalisé et que ses accès sont présents. */
export function connectorReady(id: string): boolean {
  const c = CONNECTORS[id];
  return Boolean(c && c.implemented && c.hasCredentials());
}

/** État d'un raccordement pour l'écran du super administrateur. */
export function connectorStatus(id: string): 'active_ready' | 'credentials_missing' | 'awaiting_integration' {
  const c = CONNECTORS[id];
  if (!c || !c.hasCredentials()) return 'credentials_missing';
  if (!c.implemented) return 'awaiting_integration';
  return 'active_ready';
}

/**
 * Secret partagé pour signer les notifications du prestataire simulé et de
 * l'ancien point d'entrée générique.
 */
export function webhookSecret(): string {
  const fromEnv = process.env.PAYMENT_WEBHOOK_SECRET;
  if (fromEnv) return fromEnv;
  if (isEmulator()) return 'secret-emulateur-uniquement';
  throw new Error('PAYMENT_WEBHOOK_SECRET manquant.');
}
