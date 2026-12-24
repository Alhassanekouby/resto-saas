/**
 * $1 — Abstraction du prestataire mobile money.
 *
 * Aujourd'hui : un prestataire SIMULÉ, utilisable uniquement avec les
 * émulateurs. Demain : un connecteur Orange Money / MTN MoMo (ou un
 * agrégateur) implémente la même interface, sans toucher aux écrans.
 *
 * Règle d'or : un paiement mobile n'est JAMAIS considéré comme réussi
 * sur la parole de l'application. Seule une notification signée du
 * prestataire (webhook) le confirme.
 */
import { MobileMethod } from '../domain/payments';

export interface InitiateRequest {
  paymentId: string;
  amount: number;
  currency: string;
  phone: string;
  method: MobileMethod;
}

export interface InitiateResult {
  providerRef: string;
  /** Message à afficher au caissier (ex. « Le client valide sur son téléphone »). */
  instructions: string;
}

export interface MobileMoneyProvider {
  readonly name: string;
  initiate(req: InitiateRequest): Promise<InitiateResult>;
}

export function isEmulator(): boolean {
  return process.env.FUNCTIONS_EMULATOR === 'true';
}

/** Prestataire simulé : ne contacte aucun opérateur, ne déplace aucun argent. */
export const simulatedProvider: MobileMoneyProvider = {
  name: 'simulated',
  async initiate(req) {
    return {
      providerRef: `sim_${req.paymentId}`,
      instructions: 'Simulation : validez ou refusez le paiement depuis l\'écran caisse.',
    };
  },
};

export function getProvider(): MobileMoneyProvider {
  if (isEmulator()) return simulatedProvider;
  // Aucun prestataire réel n'est encore branché : on refuse plutôt que
  // de laisser croire qu'un paiement a été demandé.
  throw new Error('Aucun prestataire mobile money configuré.');
}

/**
 * Secret partagé avec le prestataire pour signer les notifications.
 * En production, il viendra de Secret Manager (defineSecret).
 */
export function webhookSecret(): string {
  const fromEnv = process.env.PAYMENT_WEBHOOK_SECRET;
  if (fromEnv) return fromEnv;
  if (isEmulator()) return 'secret-emulateur-uniquement';
  throw new Error('PAYMENT_WEBHOOK_SECRET manquant.');
}
