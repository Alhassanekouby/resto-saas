import { onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { orderEffects, OrderState } from '../domain/orderEvents';
import { loyaltyFrom, randomCode, referralCoupon } from '../domain/loyalty';
import { businessDate } from '../domain/orders';
import { COUNTRIES } from '../domain/countries';
import { freeCode } from '../lib/coupons';

/**
 * Fidélité, après chaque changement d'une commande :
 *  - annulée sans paiement : le coupon utilisé est rendu au client ;
 *  - payée : compteur de commandes et montant dépensé du client, puis
 *    récompense du parrain à la 1re commande payée du filleul.
 * Chaque effet est marqué sur la commande : jamais appliqué deux fois.
 */
export const onOrderUpdated = onDocumentUpdated(
  { document: 'companies/{companyId}/restaurants/{restaurantId}/orders/{orderId}', region: 'europe-west1' },
  async (event) => {
    const before = event.data?.before.data() as OrderState | undefined;
    const after = event.data?.after.data() as (OrderState & { total?: number }) | undefined;
    if (!before || !after) return;
    const effects = orderEffects(before, after);
    if (!effects.releaseCoupon && !effects.countForCustomer) return;

    const companyRef = db.collection('companies').doc(event.params.companyId);
    const orderRef = event.data!.after.ref;

    await db.runTransaction(async (tx) => {
      const order = await tx.get(orderRef);
      const current = order.data() as OrderState & { total?: number };
      const uid = current.customerUid ?? null;
      const customerRef = uid ? companyRef.collection('customers').doc(uid) : null;
      const customer = customerRef ? await tx.get(customerRef) : null;

      // Lectures du parrainage (avant toute écriture).
      let sponsorRef: FirebaseFirestore.DocumentReference | null = null;
      let rewardPlan: { code: string; ref: FirebaseFirestore.DocumentReference; coupon: ReturnType<typeof referralCoupon> } | null = null;
      const countNow = effects.countForCustomer && !current.customerCounted;
      if (countNow && customer?.exists && customer.get('referredBy') && customer.get('referralRewarded') !== true) {
        const [company, loyaltySnap] = await Promise.all([
          tx.get(companyRef), tx.get(companyRef.collection('settings').doc('loyalty')),
        ]);
        const loyalty = loyaltyFrom(loyaltySnap.data());
        sponsorRef = companyRef.collection('customers').doc(String(customer.get('referredBy')));
        const sponsor = await tx.get(sponsorRef);
        if (loyalty.referralEnabled && sponsor.exists && sponsor.get('status') === 'active'
            && Number(current.total ?? 0) >= loyalty.rewardMinOrder) {
          const tz = COUNTRIES[String(company.get('country') ?? '')]?.defaultTimezone ?? 'UTC';
          const code = await freeCode(tx, companyRef.collection('coupon_codes'), () => `P-${randomCode(6)}`);
          const ref = companyRef.collection('coupons').doc();
          rewardPlan = {
            code, ref,
            coupon: referralCoupon({
              id: ref.id, code, customerUid: sponsorRef.id, reward: loyalty.referrerReward,
              today: businessDate(new Date(), tz), validityDays: loyalty.rewardValidityDays,
              source: 'referral_reward',
            }),
          };
        }
      }

      const couponRef = current.discount?.couponId
        ? companyRef.collection('coupons').doc(current.discount.couponId) : null;
      const releaseNow = effects.releaseCoupon && !current.couponReleased && couponRef;
      const coupon = releaseNow ? await tx.get(couponRef) : null;

      const now = FieldValue.serverTimestamp();
      const orderUpdate: Record<string, unknown> = {};

      if (releaseNow && couponRef) {
        if (coupon?.exists && Number(coupon.get('usedCount') ?? 0) > 0) {
          tx.update(couponRef, { usedCount: FieldValue.increment(-1), updatedAt: now });
        }
        if (customer?.exists && customerRef) {
          const uses = Number((customer.get('couponUses') ?? {})[couponRef.id] ?? 0);
          if (uses > 0) tx.update(customerRef, { [`couponUses.${couponRef.id}`]: FieldValue.increment(-1) });
        }
        orderUpdate.couponReleased = true;
      }

      if (countNow) {
        if (customer?.exists && customerRef) {
          tx.update(customerRef, {
            ordersCount: FieldValue.increment(1),
            totalSpent: FieldValue.increment(Number(current.total ?? 0)),
            lastOrderAt: now,
            ...(rewardPlan ? { referralRewarded: true } : {}),
            updatedAt: now,
          });
        }
        if (rewardPlan) {
          tx.set(rewardPlan.ref, { ...rewardPlan.coupon, createdAt: now, createdBy: 'system', updatedAt: now });
          tx.set(companyRef.collection('coupon_codes').doc(rewardPlan.code), { couponId: rewardPlan.ref.id });
        }
        orderUpdate.customerCounted = true;
      }

      if (Object.keys(orderUpdate).length > 0) tx.update(orderRef, orderUpdate);
    });
  },
);
