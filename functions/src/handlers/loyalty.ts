/**
 * Fidélité : comptes clients, coupons de réduction, parrainage.
 * Voir domain/loyalty.ts pour les règles métier.
 */
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db, auth } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { findCoupon, freeCode } from '../lib/coupons';
import {
  saveCustomerProfileSchema, companyOnlySchema, previewCouponSchema, saveCouponSchema,
  setCustomerStatusSchema, saveLoyaltySettingsSchema,
} from '../domain/schemas';
import { canManageLoyalty } from '../domain/permissions';
import {
  hasCustomerAccount, loyaltyFrom, randomCode, normalizeCode, referralCoupon, evaluateCoupon,
  CouponError, CouponDoc,
} from '../domain/loyalty';
import { priceOrder, businessDate, OrderError, ProductDoc, VatRate } from '../domain/orders';
import { COUNTRIES } from '../domain/countries';
import { localized } from '../i18n/translate';
import { protectContact, readContact, customerContext } from '../lib/protect';

const companyRefOf = (companyId: string) => db.collection('companies').doc(companyId);

/** Jour en cours dans le pays de l'entreprise (validité des coupons). */
function companyToday(company: FirebaseFirestore.DocumentSnapshot): string {
  const tz = COUNTRIES[String(company.get('country') ?? '')]?.defaultTimezone ?? 'UTC';
  return businessDate(new Date(), tz);
}

/** Client connecté avec un vrai compte (e-mail, téléphone ou Google). */
function requireCustomer(request: CallableRequest): { uid: string; token: Record<string, unknown> } {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const token = request.auth.token as Record<string, unknown>;
  if (!hasCustomerAccount(token)) {
    throw new HttpsError('failed-precondition', 'Créez un compte ou connectez-vous pour accéder à cet espace.');
  }
  return { uid: request.auth.uid, token };
}

const iso = (v: unknown): string | null => (v instanceof Timestamp ? v.toDate().toISOString() : null);

function couponView(c: CouponDoc) {
  return {
    id: c.id, code: c.code, label: c.label ?? null, type: c.type, value: c.value,
    minOrder: c.minOrder ?? null, maxDiscount: c.maxDiscount ?? null,
    validFrom: c.validFrom ?? null, validUntil: c.validUntil ?? null,
  };
}

// ---------------------------------------------------------------------------
// Client : création ou mise à jour du profil (avec code de parrainage)
// ---------------------------------------------------------------------------
export const saveCustomerProfile = onCall(callableOptions, localized(async (request) => {
  const { uid, token } = requireCustomer(request);
  const input = parseInput(saveCustomerProfileSchema, request.data);
  const companyRef = companyRefOf(input.companyId);
  const customerRef = companyRef.collection('customers').doc(uid);

  return db.runTransaction(async (tx) => {
    const [company, existing, loyaltySnap] = await Promise.all([
      tx.get(companyRef), tx.get(customerRef), tx.get(companyRef.collection('settings').doc('loyalty')),
    ]);
    if (!company.exists || company.get('status') !== 'active') {
      throw new HttpsError('failed-precondition', 'Cet établissement n\'accepte pas de comptes clients pour le moment.');
    }
    const email = typeof token.email === 'string' ? token.email : null;
    const phone = input.phone || (typeof token.phone_number === 'string' ? token.phone_number : null);
    const now = FieldValue.serverTimestamp();

    if (existing.exists) {
      tx.update(customerRef, {
        displayName: input.displayName, ...protectContact(email, phone, customerContext(input.companyId, uid)), updatedAt: now,
      });
      return { created: false, referralCode: existing.get('referralCode'), welcomeCoupon: null };
    }

    // Nouveau client : code de parrainage personnel, et parrain éventuel.
    const loyalty = loyaltyFrom(loyaltySnap.data());
    const today = companyToday(company);
    let referredBy: string | null = null;
    let welcome: ReturnType<typeof referralCoupon> | null = null;
    let welcomeRef: FirebaseFirestore.DocumentReference | null = null;

    if (input.referralCode) {
      if (!loyalty.referralEnabled) {
        throw new HttpsError('failed-precondition', 'Le parrainage n\'est pas proposé par cet établissement.');
      }
      const sponsorIndex = await tx.get(companyRef.collection('referral_codes').doc(normalizeCode(input.referralCode)));
      if (!sponsorIndex.exists) throw new HttpsError('not-found', 'Code de parrainage inconnu.');
      const sponsorUid = String(sponsorIndex.get('uid'));
      if (sponsorUid === uid) throw new HttpsError('invalid-argument', 'Vous ne pouvez pas utiliser votre propre code.');
      const sponsor = await tx.get(companyRef.collection('customers').doc(sponsorUid));
      if (!sponsor.exists || sponsor.get('status') !== 'active') {
        throw new HttpsError('failed-precondition', 'Ce code de parrainage n\'est plus actif.');
      }
      referredBy = sponsorUid;
      const code = await freeCode(tx, companyRef.collection('coupon_codes'), () => `B-${randomCode(6)}`);
      welcomeRef = companyRef.collection('coupons').doc();
      welcome = referralCoupon({
        id: welcomeRef.id, code, customerUid: uid, reward: loyalty.refereeReward,
        today, validityDays: loyalty.rewardValidityDays, source: 'referral_welcome',
      });
    }
    const referralCode = await freeCode(tx, companyRef.collection('referral_codes'), () => randomCode(6));

    tx.set(customerRef, {
      uid,
      companyId: input.companyId,
      displayName: input.displayName,
      // Coordonnées chiffrées (AES-256-GCM) ; seule la version masquée est lisible.
      ...protectContact(email, phone, customerContext(input.companyId, uid)),
      provider: (token.firebase as { sign_in_provider?: string } | undefined)?.sign_in_provider ?? null,
      referralCode,
      referredBy,
      referralRewarded: false,
      ordersCount: 0,
      totalSpent: 0,
      lastOrderAt: null,
      couponUses: {},
      status: 'active',
      createdAt: now,
      updatedAt: now,
    });
    tx.set(companyRef.collection('referral_codes').doc(referralCode), { uid, createdAt: now });
    if (welcome && welcomeRef) {
      tx.set(welcomeRef, { ...welcome, createdAt: now, createdBy: 'system', updatedAt: now });
      tx.set(companyRef.collection('coupon_codes').doc(welcome.code), { couponId: welcomeRef.id });
    }
    return { created: true, referralCode, welcomeCoupon: welcome ? couponView(welcome) : null };
  });
}));

// ---------------------------------------------------------------------------
// Client : mon compte (profil, coupons, historique des commandes)
// ---------------------------------------------------------------------------
export const customerAccount = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const uid = request.auth.uid;
  const input = parseInput(companyOnlySchema, request.data);
  const companyRef = companyRefOf(input.companyId);

  const [company, customer, coupons, loyaltySnap, orders, restaurants] = await Promise.all([
    companyRef.get(),
    companyRef.collection('customers').doc(uid).get(),
    companyRef.collection('coupons').where('customerUid', '==', uid).where('active', '==', true).get(),
    companyRef.collection('settings').doc('loyalty').get(),
    db.collectionGroup('orders').where('companyId', '==', input.companyId)
      .where('customerUid', '==', uid).orderBy('createdAt', 'desc').limit(30).get(),
    companyRef.collection('restaurants').get(),
  ]);
  if (!company.exists) throw new HttpsError('not-found', 'Entreprise introuvable.');
  const today = companyToday(company);
  const names = new Map(restaurants.docs.map((r) => [r.id, String(r.get('name') ?? '')]));
  const loyalty = loyaltyFrom(loyaltySnap.data());
  const uses = (customer.get('couponUses') ?? {}) as Record<string, number>;

  return {
    companyName: String(company.get('commercialName') ?? ''),
    hasAccount: hasCustomerAccount(request.auth.token as Record<string, unknown>),
    profile: customer.exists ? {
      displayName: customer.get('displayName'),
      ...readContact(customer.data(), customerContext(input.companyId, uid)),
      referralCode: customer.get('referralCode'),
      ordersCount: customer.get('ordersCount') ?? 0,
      totalSpent: customer.get('totalSpent') ?? 0,
      status: customer.get('status'),
    } : null,
    referral: {
      enabled: loyalty.referralEnabled,
      refereeReward: loyalty.refereeReward,
      referrerReward: loyalty.referrerReward,
    },
    coupons: coupons.docs
      .map((d) => ({ id: d.id, ...(d.data() as Omit<CouponDoc, 'id'>) }))
      .filter((c) => (!c.validUntil || c.validUntil >= today)
        && (!c.usageLimit || (c.usedCount ?? 0) < c.usageLimit)
        && ((c.perCustomerLimit ?? 1) === 0 || (uses[c.id] ?? 0) < (c.perCustomerLimit ?? 1)))
      .map((c) => couponView(c)),
    orders: orders.docs.map((d) => {
      const o = d.data();
      return {
        id: d.id,
        restaurantId: o.restaurantId,
        restaurantName: names.get(String(o.restaurantId)) ?? '',
        displayNumber: o.displayNumber,
        createdAt: iso(o.createdAt),
        status: o.status,
        paymentStatus: o.paymentStatus,
        orderType: o.orderType,
        currency: o.currency,
        total: o.total,
        discount: o.discount ? { code: o.discount.code, amount: o.discount.amount } : null,
        lines: ((o.lines ?? []) as { name: string; quantity: number }[])
          .map((l) => ({ name: l.name, quantity: l.quantity })),
      };
    }),
  };
}));

// ---------------------------------------------------------------------------
// Client : suppression de son compte dans cette entreprise
// ---------------------------------------------------------------------------
export const deleteCustomerAccount = onCall(callableOptions, localized(async (request) => {
  const { uid } = requireCustomer(request);
  const input = parseInput(companyOnlySchema, request.data);
  const companyRef = companyRefOf(input.companyId);
  const customerRef = companyRef.collection('customers').doc(uid);
  const reserved = await companyRef.collection('coupons').where('customerUid', '==', uid).get();

  await db.runTransaction(async (tx) => {
    const customer = await tx.get(customerRef);
    if (!customer.exists) return;
    const code = customer.get('referralCode');
    tx.delete(customerRef);
    if (code) tx.delete(companyRef.collection('referral_codes').doc(String(code)));
    for (const c of reserved.docs) {
      tx.update(c.ref, { active: false, updatedAt: FieldValue.serverTimestamp() });
    }
  });

  // Plus aucun compte client nulle part : le compte de connexion est supprimé.
  // Les commandes restent (obligation comptable) ; elles ne portent plus de
  // nom ni de coordonnées, seulement un identifiant technique.
  const others = await db.collectionGroup('customers').where('uid', '==', uid).limit(1).get();
  const token = request.auth!.token as Record<string, unknown>;
  let accountDeleted = false;
  if (others.empty && !token.role) {
    await auth.deleteUser(uid);
    accountDeleted = true;
  }
  return { deleted: true, accountDeleted };
}));

// ---------------------------------------------------------------------------
// Client : aperçu de la réduction d'un code promo sur le panier
// ---------------------------------------------------------------------------
export const previewCoupon = onCall(callableOptions, localized(async (request) => {
  const { uid } = requireCustomer(request);
  const input = parseInput(previewCouponSchema, request.data);
  const companyRef = companyRefOf(input.companyId);
  const restaurantRef = companyRef.collection('restaurants').doc(input.restaurantId);

  return db.runTransaction(async (tx) => {
    const [restaurant, customer] = await Promise.all([
      tx.get(restaurantRef), tx.get(companyRef.collection('customers').doc(uid)),
    ]);
    if (!restaurant.exists || restaurant.get('status') !== 'active') {
      throw new HttpsError('failed-precondition', 'Cet établissement ne prend pas de commandes.');
    }
    if (!customer.exists) throw new HttpsError('failed-precondition', 'Complétez votre profil client pour utiliser un code promo.');
    if (customer.get('status') !== 'active') {
      throw new HttpsError('permission-denied', 'Les avantages de votre compte client sont suspendus.');
    }
    const ids = [...new Set(input.items.map((i) => i.productId))];
    const snaps = await tx.getAll(...ids.map((id) => restaurantRef.collection('products').doc(id)));
    const products = new Map<string, ProductDoc>();
    for (const s of snaps) if (s.exists) products.set(s.id, { id: s.id, ...(s.data() as Omit<ProductDoc, 'id'>) });
    const { coupon } = await findCoupon(tx, companyRef, input.code);
    const day = businessDate(new Date(), String(restaurant.get('timezone') ?? 'UTC'));
    try {
      const priced = priceOrder(input.items, products, restaurant.get('vatRates') as VatRate[], day);
      const uses = Number((customer.get('couponUses') ?? {})[coupon.id] ?? 0);
      const discount = evaluateCoupon(coupon, {
        uid, today: day, subtotal: priced.total, customerUses: uses, currency: String(restaurant.get('currency')),
      });
      return { code: coupon.code, label: coupon.label ?? null, subtotal: priced.total, discount, total: priced.total - discount };
    } catch (e) {
      if (e instanceof CouponError || e instanceof OrderError) throw new HttpsError('failed-precondition', e.message);
      throw e;
    }
  });
}));

// ---------------------------------------------------------------------------
// Direction : créer ou modifier un coupon (public ou offert à un client)
// ---------------------------------------------------------------------------
export const saveCoupon = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(saveCouponSchema, request.data);
  enforce(canManageLoyalty(caller.claims, input.companyId));
  const companyRef = companyRefOf(input.companyId);
  const now = FieldValue.serverTimestamp();

  return db.runTransaction(async (tx) => {
    const editable = {
      label: input.label || null,
      minOrder: input.minOrder ?? null,
      maxDiscount: input.type === 'percent' ? (input.maxDiscount || null) : null,
      validFrom: input.validFrom ?? null,
      validUntil: input.validUntil ?? null,
      usageLimit: input.usageLimit ?? null,
      perCustomerLimit: input.perCustomerLimit,
      active: input.active,
      updatedAt: now,
      updatedBy: caller.uid,
    };

    if (input.couponId) {
      const ref = companyRef.collection('coupons').doc(input.couponId);
      const snap = await tx.get(ref);
      if (!snap.exists) throw new HttpsError('not-found', 'Coupon introuvable.');
      if (input.code && normalizeCode(input.code) !== snap.get('code')) {
        throw new HttpsError('invalid-argument', 'Le code d\'un coupon ne se modifie pas.');
      }
      const changesValue = input.type !== snap.get('type') || input.value !== snap.get('value');
      if (changesValue && Number(snap.get('usedCount') ?? 0) > 0) {
        throw new HttpsError('failed-precondition', 'Ce coupon a déjà servi : son type et sa valeur ne changent plus.');
      }
      tx.update(ref, { ...editable, type: input.type, value: input.value });
      writeAudit(tx, {
        companyId: input.companyId, action: 'coupon.updated', actor: caller,
        targetType: 'coupon', targetId: ref.id, details: { code: snap.get('code'), active: input.active },
      });
      return { couponId: ref.id, code: snap.get('code') };
    }

    if (input.customerUid) {
      const customer = await tx.get(companyRef.collection('customers').doc(input.customerUid));
      if (!customer.exists) throw new HttpsError('not-found', 'Client introuvable.');
    }
    let code: string;
    if (input.code) {
      code = normalizeCode(input.code);
      const taken = await tx.get(companyRef.collection('coupon_codes').doc(code));
      if (taken.exists) throw new HttpsError('already-exists', 'Ce code existe déjà. Choisissez-en un autre.');
    } else {
      code = await freeCode(tx, companyRef.collection('coupon_codes'), () => `C-${randomCode(6)}`);
    }
    const ref = companyRef.collection('coupons').doc();
    tx.set(ref, {
      id: ref.id, code, type: input.type, value: input.value, ...editable,
      usedCount: 0, customerUid: input.customerUid ?? null,
      source: input.customerUid ? 'gift' : 'manual',
      createdAt: now, createdBy: caller.uid,
    });
    tx.set(companyRef.collection('coupon_codes').doc(code), { couponId: ref.id });
    writeAudit(tx, {
      companyId: input.companyId, action: 'coupon.created', actor: caller,
      targetType: 'coupon', targetId: ref.id,
      details: { code, type: input.type, value: input.value, customerUid: input.customerUid ?? null },
    });
    return { couponId: ref.id, code };
  });
}));

// ---------------------------------------------------------------------------
// Direction : suspendre ou rétablir les avantages d'un client
// ---------------------------------------------------------------------------
export const setCustomerStatus = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(setCustomerStatusSchema, request.data);
  enforce(canManageLoyalty(caller.claims, input.companyId));
  const ref = companyRefOf(input.companyId).collection('customers').doc(input.customerUid);
  const batch = db.batch();
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Client introuvable.');
  batch.update(ref, {
    status: input.status, statusReason: input.reason,
    updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid,
  });
  writeAudit(batch, {
    companyId: input.companyId, action: input.status === 'blocked' ? 'customer.blocked' : 'customer.unblocked',
    actor: caller, targetType: 'customer', targetId: input.customerUid, details: { reason: input.reason },
  });
  await batch.commit();
  return { status: input.status };
}));

// ---------------------------------------------------------------------------
// Direction : réglages du parrainage
// ---------------------------------------------------------------------------
export const saveLoyaltySettings = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(saveLoyaltySettingsSchema, request.data);
  enforce(canManageLoyalty(caller.claims, input.companyId));
  const { companyId, ...settings } = input;
  const batch = db.batch();
  batch.set(companyRefOf(companyId).collection('settings').doc('loyalty'), {
    ...settings, updatedAt: FieldValue.serverTimestamp(), updatedBy: caller.uid,
  });
  writeAudit(batch, {
    companyId, action: 'loyalty.settings_updated', actor: caller,
    targetType: 'company', targetId: companyId, details: settings,
  });
  await batch.commit();
  return settings;
}));
