/**
 * Chiffrement applicatif des données sensibles (en plus du chiffrement
 * AES-256 de Google sur les disques et de TLS sur le réseau).
 *
 * AES-256-GCM (chiffrement authentifié : toute modification est détectée).
 * La clé vit dans Secret Manager (secret DATA_ENCRYPTION_KEY, 32 octets en
 * base64) et n'est jamais écrite dans Firestore ni dans le code : une fuite
 * de la base seule ne révèle donc pas les données chiffrées.
 *
 * Format stocké : « v1:<iv>.<tag>.<données> » (base64url). Le « contexte »
 * (ex. chemin du document) est lié au chiffré : un texte copié vers un autre
 * document ne se déchiffre pas.
 *
 * Rotation : mettre l'ancienne clé dans DATA_ENCRYPTION_KEY_PREVIOUS, la
 * nouvelle dans DATA_ENCRYPTION_KEY ; les anciens textes restent lisibles.
 */
import { createCipheriv, createDecipheriv, createHmac, randomBytes } from 'crypto';
import { defineSecret } from 'firebase-functions/params';

export const dataEncryptionKey = defineSecret('DATA_ENCRYPTION_KEY');

const PREFIX = 'v1:';
/** Clé de développement : UNIQUEMENT avec les émulateurs. */
const EMULATOR_KEY = Buffer.alloc(32, 7);

export class CryptoConfigError extends Error {}

function decodeKey(raw: string | undefined): Buffer | null {
  if (!raw) return null;
  const key = Buffer.from(raw.trim(), 'base64');
  if (key.length !== 32) throw new CryptoConfigError('DATA_ENCRYPTION_KEY doit faire 32 octets (base64).');
  return key;
}

function readSecret(): string | undefined {
  try {
    return dataEncryptionKey.value() || process.env.DATA_ENCRYPTION_KEY;
  } catch {
    return process.env.DATA_ENCRYPTION_KEY;
  }
}

function keys(): Buffer[] {
  const current = decodeKey(readSecret());
  const previous = decodeKey(process.env.DATA_ENCRYPTION_KEY_PREVIOUS);
  if (current) return previous ? [current, previous] : [current];
  if (process.env.FUNCTIONS_EMULATOR === 'true' || process.env.JEST_WORKER_ID) return [EMULATOR_KEY];
  throw new CryptoConfigError('Clé de chiffrement absente (secret DATA_ENCRYPTION_KEY).');
}

const b64 = (b: Buffer) => b.toString('base64url');

/** Chiffre un texte ; « context » lie le chiffré à son emplacement. */
export function encryptText(plain: string, context = ''): string {
  const iv = randomBytes(12);
  const cipher = createCipheriv('aes-256-gcm', keys()[0], iv);
  cipher.setAAD(Buffer.from(context, 'utf8'));
  const data = Buffer.concat([cipher.update(plain, 'utf8'), cipher.final()]);
  return `${PREFIX}${b64(iv)}.${b64(cipher.getAuthTag())}.${b64(data)}`;
}

export function isEncrypted(value: unknown): value is string {
  return typeof value === 'string' && value.startsWith(PREFIX);
}

/** Déchiffre ; lève une erreur si le texte a été modifié ou déplacé. */
export function decryptText(stored: string, context = ''): string {
  if (!isEncrypted(stored)) return stored; // donnée antérieure au chiffrement
  const [iv, tag, data] = stored.slice(PREFIX.length).split('.').map((p) => Buffer.from(p, 'base64url'));
  let lastError: unknown;
  for (const key of keys()) {
    try {
      const decipher = createDecipheriv('aes-256-gcm', key, iv);
      decipher.setAAD(Buffer.from(context, 'utf8'));
      decipher.setAuthTag(tag);
      return Buffer.concat([decipher.update(data), decipher.final()]).toString('utf8');
    } catch (err) {
      lastError = err;
    }
  }
  throw lastError instanceof Error ? lastError : new Error('Déchiffrement impossible.');
}

/** Chiffre un objet JSON (ex. réponse brute d'un prestataire de paiement). */
export function encryptJson(value: unknown, context = ''): string {
  return encryptText(JSON.stringify(value ?? null), context);
}

export function decryptJson<T = unknown>(stored: string, context = ''): T {
  return JSON.parse(decryptText(stored, context)) as T;
}

/**
 * Empreinte non réversible (HMAC-SHA256) : retrouver une donnée chiffrée
 * (ex. numéro de téléphone) sans la stocker en clair.
 */
export function blindIndex(value: string, purpose: string): string {
  const sub = createHmac('sha256', keys()[0]).update(`index:${purpose}`).digest();
  return createHmac('sha256', sub).update(value.trim().toLowerCase()).digest('hex');
}
