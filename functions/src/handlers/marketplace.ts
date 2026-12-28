import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { onDocumentWritten, onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { setPlatformSettingsSchema, setCompanyMarketplaceSchema } from '../domain/schemas';
import { buildEntry, entryId } from '../domain/marketplace';
import { localized } from '../i18n/translate';
import { commissionFrom, effectiveCommission, sameCommission, CommissionOverride } from '../domain/commission';

const settingsRef = () => db.collection('platform').doc('settings');
const marketplace = () => db.collection('marketplace');

function requireSuperAdmin(request: Parameters<typeof requireCaller>[0]) {
  const caller = requireCaller(request);
  if (caller.claims.role !== 'super_admin') {
    throw new HttpsError('permission-denied', 'Réservé au super administrateur de la plateforme.');
  }
  return caller;
}

/** Met à jour la fiche publique d'un établissement (ou la retire). */
async function syncRestaurant(companyId: string, restaurantId: string,
  company?: Record<string, unknown>, restaurant?: Record<string, unknown>): Promise<boolean> {
  const ref = marketplace().doc(entryId(companyId, restaurantId));
  const entry = buildEntry(companyId, restaurantId, company, restaurant);
  if (!entry) {
    await ref.delete();
    return false;
  }
  await ref.set({ ...entry, updatedAt: FieldValue.serverTimestamp() });
  return entry.listed;
}

/** Toutes les fiches d'une entreprise (changement de nom, de statut, d'inclusion). */
async function syncCompany(companyId: string, company?: Record<string, unknown>): Promise<number> {
  const restaurants = await db.collection('companies').doc(companyId).collection('restaurants').get();
  let listed = 0;
  for (const r of restaurants.docs) {
    if (await syncRestaurant(companyId, r.id, company, r.data())) listed++;
  }
  return listed;
}

// Établissement créé, modifié ou supprimé.
export const onRestaurantWritten = onDocumentWritten(
  { document: 'companies/{companyId}/restaurants/{restaurantId}', region: 'europe-west1' },
  async (event) => {
    const { companyId, restaurantId } = event.params;
    const restaurant = event.data?.after.exists ? event.data.after.data() : undefined;
    const company = restaurant ? (await db.collection('companies').doc(companyId).get()).data() : undefined;
    await syncRestaurant(companyId, restaurantId, company, restaurant);
    // Commission affichée au menu client : recopiée si elle a changé.
    if (restaurant) {
      const settings = commissionFrom((await db.collection('platform').doc('settings').get()).get('commission'));
      const eff = effectiveCommission(settings, company?.commissionOverride as CommissionOverride | undefined,
        String(restaurant.currency ?? ''));
      if (!sameCommission(restaurant.platformCommission, eff)) {
        await event.data!.after.ref.update({ platformCommission: eff });
      }
    }
  },
);

// Entreprise modifiée : seulement si ce qui est affiché a changé.
export const onCompanyUpdated = onDocumentUpdated(
  { document: 'companies/{companyId}', region: 'europe-west1' },
  async (event) => {
    const before = event.data?.before.data() ?? {};
    const after = event.data?.after.data() ?? {};
    const keys = ['commercialName', 'status', 'marketplaceListed', 'country'];
    if (keys.every((k) => before[k] === after[k])) return;
    await syncCompany(event.params.companyId, after);
  },
);

/** Super administrateur : activer ou désactiver la galaxie partenaire. */
export const setPlatformSettings = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(setPlatformSettingsSchema, request.data);
  await settingsRef().set({
    marketplaceEnabled: input.marketplaceEnabled,
    updatedAt: FieldValue.serverTimestamp(),
    updatedBy: caller.uid,
  }, { merge: true });
  // À l'activation, l'annuaire est (re)construit pour inclure les établissements existants.
  let listed = 0;
  if (input.marketplaceEnabled) {
    const companies = await db.collection('companies').get();
    for (const c of companies.docs) listed += await syncCompany(c.id, c.data());
  }
  return { marketplaceEnabled: input.marketplaceEnabled, listed };
}));

/** Super administrateur : inclure ou retirer une entreprise de la galaxie. */
export const setCompanyMarketplace = onCall(callableOptions, localized(async (request) => {
  const caller = requireSuperAdmin(request);
  const input = parseInput(setCompanyMarketplaceSchema, request.data);
  const companyRef = db.collection('companies').doc(input.companyId);
  const snap = await companyRef.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Entreprise introuvable.');
  const batch = db.batch();
  batch.update(companyRef, {
    marketplaceListed: input.listed, updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid,
  });
  writeAudit(batch, {
    companyId: input.companyId, action: input.listed ? 'marketplace.listed' : 'marketplace.unlisted',
    actor: caller, targetType: 'company', targetId: input.companyId,
  });
  await batch.commit();
  const listed = await syncCompany(input.companyId, { ...snap.data(), marketplaceListed: input.listed });
  return { listed };
}));
