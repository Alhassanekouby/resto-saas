import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { restaurantRefOf, orderAmounts } from '../lib/settlement';
import { cancelOrderSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { canCancelOrder } from '../domain/cancellation';
import { businessDate } from '../domain/orders';
import { cancelDelta } from '../domain/stats';
import { addDailyStats } from '../lib/stats';
import { localized } from '../i18n/translate';

const FLOOR_ROLES = ['company_admin', 'owner', 'manager', 'server', 'cashier'] as const;

/**
 * $4 / scénario 19 — Annulation d'une commande avec motif obligatoire.
 * Les tickets cuisine sont retirés et le numéro quitte l'écran public.
 * La commande n'est jamais supprimée : elle reste dans l'historique.
 */
export const cancelOrder = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(cancelOrderSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, FLOOR_ROLES));
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const orderRef = restaurantRef.collection('orders').doc(input.orderId);

  return db.runTransaction(async (tx) => {
    const order = await tx.get(orderRef);
    if (!order.exists) throw new HttpsError('not-found', 'Commande introuvable.');
    const pending = await tx.get(restaurantRef.collection('payments')
      .where('orderId', '==', input.orderId).where('status', '==', 'pending'));
    if (!pending.empty) {
      throw new HttpsError('failed-precondition', 'Un paiement mobile money est en attente sur cette commande.');
    }
    const tasks = await tx.get(restaurantRef.collection('kitchen_tasks').where('orderId', '==', input.orderId));
    const restaurant = await tx.get(restaurantRef);
    const { paid, refunded } = orderAmounts(order);
    const status = String(order.get('status'));
    enforce(canCancelOrder(caller.claims.role, status, paid - refunded));

    tx.update(orderRef, {
      status: 'cancelled',
      previousStatus: status,
      cancelReason: input.reason,
      cancelledBy: caller.uid,
      cancelledAt: FieldValue.serverTimestamp(),
      statusHistory: FieldValue.arrayUnion({ status: 'cancelled', at: Timestamp.now(), by: caller.uid }),
      updatedAt: FieldValue.serverTimestamp(),
    });
    for (const t of tasks.docs) {
      if (t.get('open') === true) {
        tx.update(t.ref, { status: 'cancelled', open: false, updatedAt: FieldValue.serverTimestamp() });
      }
    }
    tx.delete(restaurantRef.collection('public_board').doc(input.orderId));
    addDailyStats(tx, restaurantRef, businessDate(new Date(), String(restaurant.get('timezone') ?? 'UTC')), cancelDelta());
    writeAudit(tx, {
      companyId: input.companyId, action: 'order.cancelled', actor: caller,
      targetType: 'order', targetId: input.orderId,
      details: { restaurantId: input.restaurantId, previousStatus: status, reason: input.reason },
    });
    return { status: 'cancelled' };
  });
}));
