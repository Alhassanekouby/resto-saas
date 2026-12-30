/**
 * Coordonnées personnelles des clients (e-mail, téléphone) : stockées
 * chiffrées, avec une version masquée pour l'affichage et une empreinte
 * pour les recherches exactes. Le clair n'est jamais écrit dans Firestore.
 */
import { encryptText, decryptText, blindIndex, isEncrypted } from './crypto';

export function maskEmail(email: string | null | undefined): string | null {
  if (!email) return null;
  const [user, domain] = email.split('@');
  if (!domain) return '•••';
  return `${user.slice(0, 1)}•••@${domain}`;
}

export function maskPhone(phone: string | null | undefined): string | null {
  if (!phone) return null;
  const digits = phone.replace(/\D/g, '');
  return `••••${digits.slice(-4)}`;
}

export const customerContext = (companyId: string, uid: string) => `customers/${companyId}/${uid}`;

/** Champs à écrire pour des coordonnées (null = coordonnée absente). */
export function protectContact(email: string | null, phone: string | null, context: string): Record<string, unknown> {
  return {
    email: null,
    phone: null,
    emailEnc: email ? encryptText(email, `${context}:email`) : null,
    phoneEnc: phone ? encryptText(phone, `${context}:phone`) : null,
    emailMasked: maskEmail(email),
    phoneMasked: maskPhone(phone),
    emailIndex: email ? blindIndex(email, 'email') : null,
    phoneIndex: phone ? blindIndex(phone.replace(/[\s.-]/g, ''), 'phone') : null,
  };
}

/** Coordonnées en clair d'un document client (chiffré ou ancien format). */
export function readContact(data: Record<string, unknown> | undefined, context: string): { email: string | null; phone: string | null } {
  if (!data) return { email: null, phone: null };
  const open = (enc: unknown, plain: unknown, field: string): string | null => {
    if (isEncrypted(enc)) return decryptText(enc, `${context}:${field}`);
    return typeof plain === 'string' ? plain : null;
  };
  return { email: open(data.emailEnc, data.email, 'email'), phone: open(data.phoneEnc, data.phone, 'phone') };
}
