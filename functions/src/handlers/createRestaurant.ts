import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { createRestaurantSchema } from '../domain/schemas';
import { canCreateRestaurant } from '../domain/permissions';
import { getCountry } from '../domain/countries';
import { localized } from '../i18n/translate';

function isValidTimezone(tz: string): boolean {
  try {
    new Intl.DateTimeFormat('fr-FR', { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}

/**
 * F2 — L'administrateur client crée un établissement.
 * Le code établissement est unique dans l'entreprise.
 */
export const createRestaurant = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(createRestaurantSchema, request.data);
  enforce(canCreateRestaurant(caller.claims, input.companyId));

  const companyRef = db.collection('companies').doc(input.companyId);
  const restaurantRef = companyRef.collection('restaurants').doc();
  const codeRef = companyRef.collection('restaurant_codes').doc(input.code);

  await db.runTransaction(async (tx) => {
    const [company, existingCode] = await Promise.all([tx.get(companyRef), tx.get(codeRef)]);
    if (!company.exists) {
      throw new HttpsError('not-found', 'Entreprise introuvable.');
    }
    if (company.get('status') !== 'active') {
      throw new HttpsError('failed-precondition', 'Cette entreprise est suspendue.');
    }
    if (existingCode.exists) {
      throw new HttpsError('already-exists', `Le code ${input.code} est déjà utilisé.`);
    }

    const country = getCountry(company.get('country'));
    const timezone = input.timezone ?? country.defaultTimezone;
    if (!isValidTimezone(timezone)) {
      throw new HttpsError('invalid-argument', `Fuseau horaire inconnu : ${timezone}`);
    }
    if (!country.vatRates.some((r) => r.code === input.defaultVatRateCode)) {
      throw new HttpsError('invalid-argument', `Taux de TVA inconnu : ${input.defaultVatRateCode}`);
    }

    const now = FieldValue.serverTimestamp();
    tx.set(codeRef, { restaurantId: restaurantRef.id, createdAt: now });
    tx.set(restaurantRef, {
      id: restaurantRef.id,
      companyId: input.companyId,
      restaurantId: restaurantRef.id,
      name: input.name,
      code: input.code,
      address: input.address,
      city: input.city ?? null,
      phone: input.phone,
      email: input.email ?? null,
      cuisineType: input.cuisineType ?? null,
      timezone,
      // Pays : langue par défaut des écrans client (menu, borne, écran public).
      country: country.code,
      officialLanguage: country.officialLanguage,
      currency: country.currency,
      currencyDecimals: country.currencyDecimals,
      // Copie des taux au moment de la création : un changement de loi
      // se fera par une mise à jour explicite, jamais en silence.
      vatRates: country.vatRates,
      defaultVatRateCode: input.defaultVatRateCode,
      capacity: input.capacity ?? null,
      openingHours: input.openingHours,
      closedDays: [],
      status: 'active',
      createdAt: now,
      updatedAt: now,
      createdBy: caller.uid,
      updatedBy: caller.uid,
    });
    writeAudit(tx, {
      companyId: input.companyId,
      action: 'restaurant.created',
      actor: caller,
      targetType: 'restaurant',
      targetId: restaurantRef.id,
      details: { code: input.code, name: input.name },
    });
  });

  return { restaurantId: restaurantRef.id };
}));
