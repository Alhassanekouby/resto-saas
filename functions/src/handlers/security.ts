/**
 * Sécurité des données : consultation contrôlée des coordonnées chiffrées
 * et chiffrement des données enregistrées avant cette mise à jour.
 */
import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { canManageLoyalty } from '../domain/permissions';
import { revealCustomerContactSchema } from '../domain/schemas';
import { protectContact, readContact, customerContext } from '../lib/protect';
import { localized } from '../i18n/translate';

/**
 * Responsable de l'entreprise : afficher l'e-mail et le téléphone complets
 * d'un client (ex. pour le rappeler). Chaque consultation est journalisée.
 */
export const revealCustomerContact = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(revealCustomerContactSchema, request.data);
  enforce(canManageLoyalty(caller.claims, input.companyId));
  const ref = db.collection('companies').doc(input.companyId).collection('customers').doc(input.customerUid);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Client introuvable.');
  const contact = readContact(snap.data(), customerContext(input.companyId, input.customerUid));
  const batch = db.batch();
  writeAudit(batch, {
    companyId: input.companyId, action: 'customer.contact_revealed', actor: caller,
    targetType: 'customer', targetId: input.customerUid,
  });
  await batch.commit();
  return contact;
}));

/**
 * Super administrateur : chiffre les coordonnées des clients enregistrées
 * en clair avant l'activation du chiffrement. Peut être relancé sans risque.
 */
export const encryptExistingData = onCall({ ...callableOptions, timeoutSeconds: 540, memory: '512MiB' },
  localized(async (request) => {
    const caller = requireCaller(request);
    if (caller.claims.role !== 'super_admin') {
      throw new HttpsError('permission-denied', 'Réservé au super administrateur de la plateforme.');
    }
    const snap = await db.collectionGroup('customers').get();
    let customers = 0;
    let batch = db.batch();
    let pending = 0;
    for (const d of snap.docs) {
      const data = d.data();
      if (typeof data.email !== 'string' && typeof data.phone !== 'string') continue;
      const companyId = d.ref.parent.parent!.id;
      const context = customerContext(companyId, d.id);
      const current = readContact(data, context);
      batch.update(d.ref, { ...protectContact(current.email, current.phone, context), updatedAt: FieldValue.serverTimestamp() });
      customers++;
      if (++pending === 400) {
        await batch.commit();
        batch = db.batch();
        pending = 0;
      }
    }
    if (pending > 0) await batch.commit();
    return { customers };
  }));
