import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db, auth } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { getOrCreateUser, assertFreeOrSameCompany, invitationLinkForDev } from '../lib/users';
import { inviteEmployeeSchema } from '../domain/schemas';
import { canInviteEmployee, claimsForEmployee } from '../domain/permissions';
import { localized } from '../i18n/translate';

/**
 * F3 — Un responsable invite un employé et lui attribue un rôle
 * et des établissements.
 */
export const inviteEmployee = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(inviteEmployeeSchema, request.data);
  enforce(canInviteEmployee(caller.claims, input.companyId, input.role, input.restaurantIds));

  const companyRef = db.collection('companies').doc(input.companyId);

  // Chaque établissement demandé doit exister dans CETTE entreprise.
  const restaurantRefs = input.restaurantIds.map((id) => companyRef.collection('restaurants').doc(id));
  if (restaurantRefs.length > 0) {
    const snaps = await db.getAll(...restaurantRefs);
    const missing = snaps.filter((s) => !s.exists).map((s) => s.id);
    if (missing.length > 0) {
      throw new HttpsError('not-found', `Établissement(s) introuvable(s) : ${missing.join(', ')}`);
    }
  }

  const displayName = `${input.firstName} ${input.lastName}`;
  const { user } = await getOrCreateUser(input.email, displayName);
  assertFreeOrSameCompany(user, input.companyId);
  if (user.uid === caller.uid) {
    throw new HttpsError('failed-precondition', 'Vous ne pouvez pas modifier votre propre rôle.');
  }

  const claims = claimsForEmployee(input.companyId, input.role, input.restaurantIds);
  const now = FieldValue.serverTimestamp();
  const batch = db.batch();

  batch.set(db.collection('users').doc(user.uid), {
    id: user.uid,
    email: input.email,
    displayName,
    companyId: input.companyId,
    role: claims.role,
    restaurantIds: claims.restaurantIds,
    status: 'invited',
    updatedAt: now,
    updatedBy: caller.uid,
  }, { merge: true });

  batch.set(companyRef.collection('employees').doc(user.uid), {
    id: user.uid,
    companyId: input.companyId,
    firstName: input.firstName,
    lastName: input.lastName,
    email: input.email,
    phone: input.phone ?? null,
    role: claims.role,
    restaurantIds: claims.restaurantIds,
    status: 'invited',
    hiredAt: now,
    updatedAt: now,
    updatedBy: caller.uid,
    createdBy: caller.uid,
  }, { merge: true });

  writeAudit(batch, {
    companyId: input.companyId,
    action: 'employee.invited',
    actor: caller,
    targetType: 'employee',
    targetId: user.uid,
    details: { role: claims.role, restaurantIds: claims.restaurantIds },
  });

  await batch.commit();
  await auth.setCustomUserClaims(user.uid, { ...claims });

  return {
    uid: user.uid,
    invitationLink: await invitationLinkForDev(input.email),
  };
}));
