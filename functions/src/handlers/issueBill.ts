import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { writeAudit } from '../lib/audit';
import { restaurantRefOf } from '../lib/settlement';
import { issueBillSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { buildBill } from '../domain/bill';
import { localized } from '../i18n/translate';

const FLOOR_ROLES = ['company_admin', 'owner', 'manager', 'server', 'cashier'] as const;

/**
 * Émet l'addition d'une commande (à présenter au client avant paiement),
 * avec les suggestions de pourboire de l'établissement. Chaque émission est
 * comptée et tracée ; l'addition peut être réémise (après un ajout…).
 */
export const issueBill = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(issueBillSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, FLOOR_ROLES));
  const restaurantRef = restaurantRefOf(input.companyId, input.restaurantId);
  const orderRef = restaurantRef.collection('orders').doc(input.orderId);

  return db.runTransaction(async (tx) => {
    const [order, restaurant, company] = await Promise.all([
      tx.get(orderRef), tx.get(restaurantRef), tx.get(restaurantRef.parent.parent!),
    ]);
    if (!order.exists) throw new HttpsError('not-found', 'Commande introuvable.');
    if (order.get('status') === 'cancelled') {
      throw new HttpsError('failed-precondition', 'Cette commande est annulée.');
    }
    const billNumber = Number(order.get('billCount') ?? 0) + 1;
    const bill = buildBill({
      order: { id: order.id, ...order.data() },
      restaurant: restaurant.data() ?? {},
      company: company.data() ?? {},
      issuedAtIso: new Date().toISOString(),
      billNumber,
    });
    tx.update(orderRef, {
      billCount: billNumber,
      lastBillAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });
    writeAudit(tx, {
      companyId: input.companyId, action: 'order.bill_issued', actor: caller,
      targetType: 'order', targetId: input.orderId,
      details: { restaurantId: input.restaurantId, billNumber, remaining: bill.remaining },
    });
    return bill;
  });
}));
