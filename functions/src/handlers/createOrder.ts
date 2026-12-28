import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { parseInput, callableOptions } from '../lib/callable';
import { createOrderSchema } from '../domain/schemas';
import { priceOrder, businessDate, OrderError, ProductDoc, VatRate } from '../domain/orders';
import { planKitchenTasks } from '../domain/kitchen';
import { boardStatusFor } from '../domain/board';
import { orderCreatedDelta } from '../domain/stats';
import { addDailyStats } from '../lib/stats';
import { localized } from '../i18n/translate';
import { findCoupon } from '../lib/coupons';
import { commissionFrom, effectiveCommission, commissionAmount, CommissionOverride } from '../domain/commission';
import { applyDiscount, evaluateCoupon, hasCustomerAccount, CouponError, DiscountedTotals } from '../domain/loyalty';

/** Rôles autorisés à saisir une commande pour un client (C4). */
const STAFF_ORDER_ROLES = ['company_admin', 'owner', 'manager', 'server', 'cashier'];

/**
 * C1 à C4 — Création d'une commande (QR code, serveur, borne).
 * Un seul moteur pour tous les canaux : recalcul complet côté serveur,
 * numéro attribué par compteur transactionnel, protection contre les doublons.
 */
export const createOrder = onCall(callableOptions, localized(async (request) => {
  if (!request.auth) {
    // Les clients sont connectés de façon anonyme par l'application.
    throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  }
  const input = parseInput(createOrderSchema, request.data);
  const token = request.auth.token as Record<string, unknown>;
  const uid = request.auth.uid;

  // Un serveur qui saisit une commande doit appartenir à l'établissement.
  if (input.channel === 'waiter') {
    const role = String(token.role ?? '');
    const sameCompany = token.companyId === input.companyId;
    const allRestaurants = role === 'company_admin' || role === 'owner';
    const restaurantIds = Array.isArray(token.restaurantIds) ? (token.restaurantIds as string[]) : [];
    if (!STAFF_ORDER_ROLES.includes(role) || !sameCompany
        || (!allRestaurants && !restaurantIds.includes(input.restaurantId))) {
      throw new HttpsError('permission-denied', 'Vous ne pouvez pas saisir de commande pour cet établissement.');
    }
  }

  const restaurantRef = db.collection('companies').doc(input.companyId)
    .collection('restaurants').doc(input.restaurantId);
  // L'identifiant de la commande EST la clé d'idempotence : un second envoi
  // retrouve la commande existante au lieu d'en créer une deuxième.
  const orderRef = restaurantRef.collection('orders').doc(input.idempotencyKey);

  try {
    return await db.runTransaction(async (tx) => {
      const existing = await tx.get(orderRef);
      if (existing.exists) {
        const o = existing.data()!;
        if (o.createdByUid !== uid) {
          throw new HttpsError('already-exists', 'Cette commande existe déjà.');
        }
        return summary(orderRef.id, o);
      }

      const restaurant = await tx.get(restaurantRef);
      if (!restaurant.exists || restaurant.get('status') !== 'active') {
        throw new HttpsError('failed-precondition', 'Cet établissement ne prend pas de commandes.');
      }

      const productIds = [...new Set(input.items.map((i) => i.productId))];
      const snaps = await tx.getAll(...productIds.map((id) => restaurantRef.collection('products').doc(id)));
      const products = new Map<string, ProductDoc>();
      for (const s of snaps) {
        if (s.exists) products.set(s.id, { id: s.id, ...(s.data() as Omit<ProductDoc, 'id'>) });
      }

      // Promotions : valables selon le jour d'activité de l'établissement.
      const timezone = String(restaurant.get('timezone') ?? 'UTC');
      const day = businessDate(new Date(), timezone);
      const priced = priceOrder(input.items, products, restaurant.get('vatRates') as VatRate[], day);

      // Fidélité : code promo, réservé aux clients connectés avec un compte.
      let totals: DiscountedTotals = {
        subtotal: priced.total, discountAmount: 0, total: priced.total,
        vatTotal: priced.vatTotal, vatBreakdown: priced.vatBreakdown,
      };
      let applied: { couponRef: FirebaseFirestore.DocumentReference; customerRef: FirebaseFirestore.DocumentReference;
        discount: Record<string, unknown> } | null = null;
      if (input.couponCode) {
        if (input.channel === 'waiter' || !hasCustomerAccount(token)) {
          throw new HttpsError('failed-precondition', 'Connectez-vous à votre compte client pour utiliser un code promo.');
        }
        const companyRef = restaurantRef.parent.parent!;
        const customerRef = companyRef.collection('customers').doc(uid);
        const customer = await tx.get(customerRef);
        if (!customer.exists) {
          throw new HttpsError('failed-precondition', 'Complétez votre profil client pour utiliser un code promo.');
        }
        if (customer.get('status') !== 'active') {
          throw new HttpsError('permission-denied', 'Les avantages de votre compte client sont suspendus.');
        }
        const { ref: couponRef, coupon } = await findCoupon(tx, companyRef, input.couponCode);
        const amount = evaluateCoupon(coupon, {
          uid, today: day, subtotal: priced.total,
          customerUses: Number((customer.get('couponUses') ?? {})[coupon.id] ?? 0),
          currency: String(restaurant.get('currency')),
        });
        totals = applyDiscount(priced, amount);
        applied = {
          couponRef,
          customerRef,
          discount: {
            couponId: coupon.id, code: coupon.code, label: coupon.label ?? null,
            type: coupon.type, value: coupon.value, amount: totals.discountAmount,
          },
        };
      }

      if (input.expectedTotal !== undefined && input.expectedTotal !== totals.total) {
        throw new HttpsError('failed-precondition',
          'Les prix du menu ont changé. Vérifiez votre panier.', { total: totals.total });
      }

      // Numéro de commande : compteur par établissement et par jour.
      const counterRef = restaurantRef.collection('counters').doc(`orders-${day}`);
      // Commission de la plateforme : réglage général et exception éventuelle de l'entreprise.
      const [platformSnap, companySnap] = await Promise.all([
        tx.get(db.collection('platform').doc('settings')),
        tx.get(restaurantRef.parent.parent!),
      ]);
      const commission = effectiveCommission(
        commissionFrom(platformSnap.get('commission')),
        companySnap.get('commissionOverride') as CommissionOverride | undefined,
        String(restaurant.get('currency')),
      );
      const platformFee = commissionAmount(totals.total, commission);

      const counter = await tx.get(counterRef);
      const number = (counter.exists ? Number(counter.get('value')) : 0) + 1;

      // T1 — La table de la commande passe « occupée » (si elle existe au plan de salle).
      const tableSnap = input.tableLabel
        ? await tx.get(restaurantRef.collection('tables').where('label', '==', input.tableLabel).limit(1))
        : null;
      const table = tableSnap && !tableSnap.empty ? tableSnap.docs[0] : null;

      const isStaff = input.channel === 'waiter';
      const order = {
        id: orderRef.id,
        companyId: input.companyId,
        restaurantId: input.restaurantId,
        number,
        displayNumber: String(number).padStart(3, '0'),
        businessDate: day,
        channel: input.channel,
        orderType: input.orderType,
        tableLabel: input.tableLabel ?? null,
        tableId: null as string | null,
        customerName: input.customerName || null,
        note: input.note || null,
        ...priced,
        // Après réduction éventuelle : total à payer et TVA recalculée.
        subtotal: totals.subtotal,
        total: totals.total,
        vatTotal: totals.vatTotal,
        vatBreakdown: totals.vatBreakdown,
        discount: applied?.discount ?? null,
        // Frais de service de la plateforme : payés par le client en plus du
        // total TTC, hors TVA et hors chiffre d'affaires ; dus à l'éditeur.
        platformFee,
        platformFeePaid: 0,
        commission: commission ? { ...commission, amount: platformFee } : null,
        currency: String(restaurant.get('currency')),
        status: 'new',
        paymentStatus: 'unpaid',
        createdByUid: uid,
        // Le client anonyme peut suivre sa commande ; pas un serveur.
        customerUid: isStaff ? null : uid,
        takenBy: isStaff ? uid : null,
        statusHistory: [{ status: 'new', at: Timestamp.now(), by: uid }],
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      };

      // K1 — Un ticket par poste de préparation, pour l'écran cuisine.
      const plan = planKitchenTasks(priced.lines);
      const kitchenStations = [...plan.keys()];

      tx.set(counterRef, { value: number, day, updatedAt: FieldValue.serverTimestamp() });
      if (applied) {
        const couponId = String(applied.discount.couponId);
        tx.update(applied.couponRef, { usedCount: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp() });
        tx.update(applied.customerRef, {
          [`couponUses.${couponId}`]: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp(),
        });
      }
      addDailyStats(tx, restaurantRef, day, orderCreatedDelta(input.channel, input.orderType));
      tx.set(orderRef, { ...order, tableId: table?.id ?? null, kitchenStations });
      // P1 — Écran public : uniquement le numéro et l'état, ni nom ni montant.
      tx.set(restaurantRef.collection('public_board').doc(orderRef.id), {
        displayNumber: order.displayNumber,
        status: boardStatusFor('new'),
        businessDate: day,
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (table) {
        tx.update(table.ref, {
          status: 'occupied',
          lastOrderAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
          updatedBy: uid,
        });
      }

      for (const [station, items] of plan) {
        const taskRef = restaurantRef.collection('kitchen_tasks').doc(`${orderRef.id}_${station}`);
        tx.set(taskRef, {
          id: taskRef.id,
          companyId: input.companyId,
          restaurantId: input.restaurantId,
          orderId: orderRef.id,
          displayNumber: order.displayNumber,
          station,
          items,
          orderType: order.orderType,
          tableLabel: order.tableLabel,
          customerName: order.customerName,
          orderNote: order.note,
          channel: order.channel,
          status: 'pending',
          // « open » permet à l'écran cuisine de filtrer sans index composite.
          open: true,
          createdAt: FieldValue.serverTimestamp(),
          updatedAt: FieldValue.serverTimestamp(),
        });
      }
      return summary(orderRef.id, order);
    });
  } catch (err) {
    if (err instanceof OrderError || err instanceof CouponError) {
      throw new HttpsError('failed-precondition', err.message);
    }
    throw err;
  }
}));

function summary(id: string, o: Record<string, unknown>) {
  return {
    orderId: id,
    number: o.number,
    displayNumber: o.displayNumber,
    total: o.total,
    platformFee: o.platformFee ?? 0,
    currency: o.currency,
    status: o.status,
  };
}
