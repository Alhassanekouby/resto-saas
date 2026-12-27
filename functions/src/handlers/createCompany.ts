import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db, auth } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { getOrCreateUser, assertFreeOrSameCompany, invitationLinkForDev } from '../lib/users';
import { createCompanySchema } from '../domain/schemas';
import { canCreateCompany } from '../domain/permissions';
import { getCountry } from '../domain/countries';
import { localized } from '../i18n/translate';

/**
 * F1 — Le super administrateur crée une entreprise cliente
 * et son administrateur.
 */
export const createCompany = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  enforce(canCreateCompany(caller.claims));
  const input = parseInput(createCompanySchema, request.data);
  const country = getCountry(input.country);
  const taxId = input.taxId.replace(/\s+/g, '').toUpperCase();

  // Un identifiant fiscal ne peut être enregistré qu'une fois par pays.
  const duplicate = await db
    .collection('companies')
    .where('country', '==', country.code)
    .where('taxId', '==', taxId)
    .get();
  // Un compte supprimé libère son identifiant fiscal.
  if (duplicate.docs.some((d) => d.get('status') !== 'deleted')) {
    throw new HttpsError('already-exists', `Une entreprise avec ce ${country.taxIdLabel} existe déjà.`);
  }

  const companyRef = db.collection('companies').doc();
  const companyId = companyRef.id;
  const adminName = `${input.admin.firstName} ${input.admin.lastName}`;

  const { user } = await getOrCreateUser(input.admin.email, adminName);
  assertFreeOrSameCompany(user, companyId);

  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.set(companyRef, {
    id: companyId,
    companyId,
    legalName: input.legalName,
    commercialName: input.commercialName,
    country: country.code,
    currency: country.currency,
    taxId,
    taxIdLabel: country.taxIdLabel,
    rccm: input.rccm,
    registryLabel: country.registryLabel,
    officialLanguage: country.officialLanguage,
    headOfficeAddress: input.headOfficeAddress,
    phone: input.phone,
    email: input.email,
    legalRepresentative: input.legalRepresentative,
    plan: 'starter',
    subscriptionStatus: 'trial',
    status: 'active',
    createdAt: now,
    updatedAt: now,
    createdBy: caller.uid,
    updatedBy: caller.uid,
  });

  batch.set(db.collection('users').doc(user.uid), {
    id: user.uid,
    email: input.admin.email,
    displayName: adminName,
    companyId,
    role: 'company_admin',
    restaurantIds: [],
    status: 'invited',
    createdAt: now,
    updatedAt: now,
    createdBy: caller.uid,
    updatedBy: caller.uid,
  }, { merge: true });

  batch.set(companyRef.collection('employees').doc(user.uid), {
    id: user.uid,
    companyId,
    firstName: input.admin.firstName,
    lastName: input.admin.lastName,
    email: input.admin.email,
    role: 'company_admin',
    restaurantIds: [],
    status: 'invited',
    createdAt: now,
    updatedAt: now,
    createdBy: caller.uid,
    updatedBy: caller.uid,
  });

  writeAudit(batch, {
    companyId,
    action: 'company.created',
    actor: caller,
    targetType: 'company',
    targetId: companyId,
    details: { adminUid: user.uid, adminEmail: input.admin.email },
  });

  await batch.commit();
  // Les claims ne sont posés qu'une fois les documents écrits.
  await auth.setCustomUserClaims(user.uid, { role: 'company_admin', companyId, restaurantIds: [] });

  return {
    companyId,
    adminUid: user.uid,
    invitationLink: await invitationLinkForDev(input.admin.email),
  };
}));
