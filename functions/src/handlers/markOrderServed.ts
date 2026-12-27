import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { markOrderServedSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { canMarkServed } from '../domain/board';
import { localized } from '../i18n/translate';

const FLOOR_ROLES = ['company_admin', 'owner', 'manager', 'server', 'cashier'] as const;

/**
 * La commande prête a été remise au client : elle disparaît de l'écran public.
 */
export const markOrderServed = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(markOrderServedSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, FLOOR_ROLES));

  const restaurantRef = db.collection('companies').doc(input.companyId)
    .collection('restaurants').doc(input.restaurantId);
  const orderRef = restaurantRef.collection('orders').doc(input.orderId);

  return db.runTransaction(async (tx) => {
    const order = await tx.get(orderRef);
    if (!order.exists) {
      throw new HttpsError('not-found', 'Commande introuvable.');
    }
    if (!canMarkServed(String(order.get('status')))) {
      throw new HttpsError('failed-precondition', 'Seule une commande prête peut être remise au client.');
    }
    const now = FieldValue.serverTimestamp();
    tx.update(orderRef, {
      status: 'served',
      servedAt: now,
      statusHistory: FieldValue.arrayUnion({ status: 'served', at: Timestamp.now(), by: caller.uid }),
      updatedAt: now,
    });
    tx.delete(restaurantRef.collection('public_board').doc(orderRef.id));
    return { status: 'served' };
  });
}));
