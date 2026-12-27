import { onCall, HttpsError } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { requireCaller, parseInput, enforce, callableOptions } from '../lib/callable';
import { updateKitchenTaskSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { nextTaskStatus, orderStatusFromTasks, TaskStatus } from '../domain/kitchen';
import { boardStatusFor } from '../domain/board';
import { localized } from '../i18n/translate';

const KITCHEN_ROLES = ['company_admin', 'owner', 'manager', 'cook'] as const;

/**
 * K2 — Un poste commence ou termine sa partie de la commande.
 * La commande passe « en préparation », puis « prête » quand tous
 * les postes ont terminé.
 */
export const updateKitchenTask = onCall(callableOptions, localized(async (request) => {
  const caller = requireCaller(request);
  const input = parseInput(updateKitchenTaskSchema, request.data);
  enforce(canActInRestaurant(caller.claims, input.companyId, input.restaurantId, KITCHEN_ROLES));

  const restaurantRef = db.collection('companies').doc(input.companyId)
    .collection('restaurants').doc(input.restaurantId);
  const taskRef = restaurantRef.collection('kitchen_tasks').doc(input.taskId);

  return db.runTransaction(async (tx) => {
    const task = await tx.get(taskRef);
    if (!task.exists) {
      throw new HttpsError('not-found', 'Ticket introuvable.');
    }
    const orderRef = restaurantRef.collection('orders').doc(String(task.get('orderId')));
    const [order, siblings] = await Promise.all([
      tx.get(orderRef),
      tx.get(restaurantRef.collection('kitchen_tasks').where('orderId', '==', orderRef.id)),
    ]);
    if (!order.exists) {
      throw new HttpsError('not-found', 'Commande introuvable.');
    }
    if (order.get('status') === 'cancelled') {
      throw new HttpsError('failed-precondition', 'Cette commande a été annulée.');
    }

    let newStatus: TaskStatus;
    try {
      newStatus = nextTaskStatus(task.get('status') as TaskStatus, input.action);
    } catch (e) {
      throw new HttpsError('failed-precondition', (e as Error).message);
    }

    const statuses = siblings.docs.map((d) =>
      d.id === task.id ? newStatus : (d.get('status') as TaskStatus));
    const orderStatus = orderStatusFromTasks(statuses);
    const now = FieldValue.serverTimestamp();

    tx.update(taskRef, {
      status: newStatus,
      open: newStatus !== 'done',
      ...(newStatus === 'in_progress' ? { startedAt: now } : {}),
      ...(newStatus === 'done' ? { doneAt: now } : {}),
      updatedAt: now,
      updatedBy: caller.uid,
    });

    // L'état de la commande n'avance jamais à reculons (servie, terminée…).
    const current = String(order.get('status'));
    const rank = ['new', 'preparing', 'ready'];
    if (rank.includes(current) && rank.indexOf(orderStatus) > rank.indexOf(current)) {
      tx.update(orderRef, {
        status: orderStatus,
        statusHistory: FieldValue.arrayUnion({ status: orderStatus, at: Timestamp.now(), by: caller.uid }),
        ...(orderStatus === 'ready' ? { readyAt: now } : {}),
        updatedAt: now,
      });
      // Écran public : le numéro passe dans la colonne « Prêtes ».
      tx.set(restaurantRef.collection('public_board').doc(orderRef.id), {
        displayNumber: order.get('displayNumber'),
        status: boardStatusFor(orderStatus),
        businessDate: order.get('businessDate'),
        ...(orderStatus === 'ready' ? { readyAt: now } : {}),
        updatedAt: now,
      }, { merge: true });
    }

    return { taskStatus: newStatus, orderStatus: rank.includes(current) ? orderStatus : current };
  });
}));
