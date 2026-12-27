import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { getStorage } from 'firebase-admin/storage';
import { db, auth } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { manageCompanySchema } from '../domain/schemas';
import { canCreateCompany } from '../domain/permissions';
import { planCompanyAction, deletionConfirmed, chunks } from '../domain/companyLifecycle';
import { localized } from '../i18n/translate';

/**
 * Super administrateur : suspendre, réactiver, résilier l'abonnement ou
 * supprimer le compte d'une entreprise cliente (voir domain/companyLifecycle).
 */
export const manageCompany = onCall({ ...callableOptions, timeoutSeconds: 300 }, localized(async (request) => {
  const caller = requireCaller(request);
  enforce(canCreateCompany(caller.claims)); // super administrateur uniquement
  const input = parseInput(manageCompanySchema, request.data);

  const companyRef = db.collection('companies').doc(input.companyId);
  const company = await companyRef.get();
  if (!company.exists) throw new HttpsError('not-found', 'Entreprise introuvable.');

  const plan = planCompanyAction({
    status: String(company.get('status') ?? 'active'),
    subscriptionStatus: String(company.get('subscriptionStatus') ?? 'trial'),
    previousSubscriptionStatus: company.get('previousSubscriptionStatus') ?? null,
  }, input.action);
  if (!plan.allowed) throw new HttpsError('failed-precondition', plan.reason);

  if (input.action === 'delete'
      && !deletionConfirmed(String(company.get('commercialName') ?? ''), input.confirmName)) {
    throw new HttpsError('invalid-argument',
      'Le nom saisi ne correspond pas au nom commercial de l\'entreprise.');
  }

  const now = FieldValue.serverTimestamp();
  const [restaurants, users] = await Promise.all([
    companyRef.collection('restaurants').get(),
    db.collection('users').where('companyId', '==', input.companyId).get(),
  ]);

  // 1. Fiche entreprise, établissements (menus QR code et bornes), audit.
  const batch = db.batch();
  batch.update(companyRef, {
    ...plan.next,
    statusReason: input.reason,
    statusChangedAt: now,
    statusChangedBy: caller.uid,
    ...(input.action === 'cancel' ? { cancelledAt: now } : {}),
    ...(input.action === 'delete' ? { deletedAt: now } : {}),
    updatedAt: now,
    updatedBy: caller.uid,
  });
  for (const r of restaurants.docs) {
    if (plan.access === 'restore') {
      const before = r.get('statusBeforeSuspension');
      if (before) batch.update(r.ref, { status: before, statusBeforeSuspension: FieldValue.delete(), updatedAt: now });
    } else if (r.get('status') === 'active') {
      // Établissement fermé au public : menu QR code et borne indisponibles.
      batch.update(r.ref, { status: 'suspended', statusBeforeSuspension: 'active', updatedAt: now });
    }
  }
  writeAudit(batch, {
    companyId: input.companyId,
    action: plan.auditAction,
    actor: caller,
    targetType: 'company',
    targetId: input.companyId,
    details: { reason: input.reason, usersCount: users.size },
  });
  await batch.commit();

  // 2. Comptes du personnel.
  const uids = users.docs.map((d) => d.id);
  if (plan.access === 'block') {
    // On ne marque que les comptes coupés ICI, pour ne réactiver qu'eux.
    for (const group of chunks(uids, 100)) {
      const found = await auth.getUsers(group.map((uid) => ({ uid })));
      for (const u of found.users.filter((x) => !x.disabled)) {
        await auth.updateUser(u.uid, { disabled: true });
        await auth.revokeRefreshTokens(u.uid);
        await db.collection('users').doc(u.uid).update({ disabledWithCompany: true, updatedAt: now });
      }
    }
  } else if (plan.access === 'restore') {
    for (const d of users.docs.filter((x) => x.get('disabledWithCompany') === true)) {
      await auth.updateUser(d.id, { disabled: false }).catch(() => undefined);
      await d.ref.update({ disabledWithCompany: FieldValue.delete(), updatedAt: now });
    }
  } else {
    // Suppression : comptes de connexion et données personnelles du personnel.
    for (const group of chunks(uids, 1000)) await auth.deleteUsers(group);
    const employees = await companyRef.collection('employees').get();
    for (const group of chunks([...users.docs, ...employees.docs], 400)) {
      const b = db.batch();
      for (const d of group) b.delete(d.ref);
      await b.commit();
    }
    // Photos des produits.
    await getStorage().bucket().deleteFiles({ prefix: `companies/${input.companyId}/` })
      .catch(() => undefined);
  }

  return { companyId: input.companyId, ...plan.next, usersAffected: uids.length };
}));
