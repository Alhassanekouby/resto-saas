/**
 * Tchat restaurant ↔ client, par commande. Les messages sont chiffrés
 * (AES-256-GCM) dans Firestore ; on ne les lit qu'au travers de ces
 * fonctions, qui vérifient que l'appelant est le client de la commande ou
 * un membre du personnel de l'établissement.
 */
import { onCall, HttpsError, CallableRequest } from 'firebase-functions/v2/https';
import { FieldValue, Timestamp } from 'firebase-admin/firestore';
import { db } from '../lib/firebase';
import { parseInput, callableOptions } from '../lib/callable';
import { encryptText, decryptText } from '../lib/crypto';
import { sendOrderMessageSchema, listOrderMessagesSchema } from '../domain/schemas';
import { canActInRestaurant } from '../domain/permissions';
import { ROLES, Role } from '../domain/roles';
import { chatOpen, ChatSide } from '../domain/chat';
import { localized } from '../i18n/translate';

const STAFF_ROLES: readonly string[] = ROLES.filter((r) => r !== 'super_admin');

interface Ids { companyId: string; restaurantId: string; orderId: string }

const orderRefOf = (i: Ids) => db.collection('companies').doc(i.companyId)
  .collection('restaurants').doc(i.restaurantId).collection('orders').doc(i.orderId);

/** Côté de l'appelant dans la conversation, ou refus. */
async function sideOf(request: CallableRequest, ids: Ids, order: FirebaseFirestore.DocumentSnapshot): Promise<ChatSide> {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Session expirée, rechargez la page.');
  const token = request.auth.token as Record<string, unknown>;
  const role = token.role as Role | undefined;
  if (role && role !== 'super_admin' && STAFF_ROLES.includes(role)) {
    const decision = canActInRestaurant({
      role,
      companyId: typeof token.companyId === 'string' ? token.companyId : undefined,
      restaurantIds: Array.isArray(token.restaurantIds) ? token.restaurantIds as string[] : [],
    }, ids.companyId, ids.restaurantId, STAFF_ROLES);
    if (decision.allowed) return 'staff';
  }
  const owner = order.get('customerUid');
  if (owner && owner === request.auth.uid) return 'customer';
  throw new HttpsError('permission-denied', 'Cette conversation ne vous concerne pas.');
}

const context = (i: Ids, messageId: string) => `chat/${i.companyId}/${i.restaurantId}/${i.orderId}/${messageId}`;

export const sendOrderMessage = onCall(callableOptions, localized(async (request) => {
  const input = parseInput(sendOrderMessageSchema, request.data);
  const orderRef = orderRefOf(input);
  const order = await orderRef.get();
  if (!order.exists) throw new HttpsError('not-found', 'Commande introuvable.');
  const side = await sideOf(request, input, order);
  const created = order.get('createdAt') as Timestamp | undefined;
  if (!chatOpen(created ? created.toMillis() : null, Date.now(), String(order.get('status')))) {
    throw new HttpsError('failed-precondition', 'La conversation de cette commande est close.');
  }
  const messageRef = orderRef.collection('messages').doc();
  const token = request.auth!.token as Record<string, unknown>;
  const authorName = side === 'staff'
    ? String(token.name ?? token.email ?? '')
    : String(order.get('customerName') ?? '');
  const batch = db.batch();
  batch.set(messageRef, {
    from: side,
    authorUid: request.auth!.uid,
    authorName: authorName ? encryptText(authorName, `${context(input, messageRef.id)}:author`) : null,
    textEnc: encryptText(input.text, context(input, messageRef.id)),
    createdAt: FieldValue.serverTimestamp(),
  });
  // En-tête visible (sans le contenu) : badges de messages non lus.
  batch.update(orderRef, {
    'chat.count': FieldValue.increment(1),
    'chat.lastAt': FieldValue.serverTimestamp(),
    'chat.lastFrom': side,
    [side === 'customer' ? 'chat.unreadByStaff' : 'chat.unreadByCustomer']: FieldValue.increment(1),
    [side === 'customer' ? 'chat.unreadByCustomer' : 'chat.unreadByStaff']: 0,
  });
  await batch.commit();
  return { messageId: messageRef.id };
}));

/** Messages de la conversation (déchiffrés) ; les marque comme lus. */
export const listOrderMessages = onCall(callableOptions, localized(async (request) => {
  const input = parseInput(listOrderMessagesSchema, request.data);
  const orderRef = orderRefOf(input);
  const order = await orderRef.get();
  if (!order.exists) throw new HttpsError('not-found', 'Commande introuvable.');
  const side = await sideOf(request, input, order);
  const snap = await orderRef.collection('messages').orderBy('createdAt', 'asc').limitToLast(300).get();
  const messages = snap.docs.map((d) => {
    const ctx = context(input, d.id);
    const author = d.get('authorName');
    let text = '';
    try {
      text = decryptText(String(d.get('textEnc') ?? ''), ctx);
    } catch {
      text = '⚠';
    }
    return {
      id: d.id,
      from: d.get('from') as ChatSide,
      mine: d.get('authorUid') === request.auth!.uid,
      authorName: typeof author === 'string' ? (() => {
        try { return decryptText(author, `${ctx}:author`); } catch { return ''; }
      })() : '',
      text,
      at: (d.get('createdAt') as Timestamp | undefined)?.toMillis() ?? Date.now(),
    };
  });
  const unreadField = side === 'customer' ? 'chat.unreadByCustomer' : 'chat.unreadByStaff';
  const chat = (order.get('chat') ?? {}) as Record<string, unknown>;
  if (Number(chat[side === 'customer' ? 'unreadByCustomer' : 'unreadByStaff'] ?? 0) > 0) {
    await orderRef.update({ [unreadField]: 0 });
  }
  const created = order.get('createdAt') as Timestamp | undefined;
  return {
    side,
    open: chatOpen(created ? created.toMillis() : null, Date.now(), String(order.get('status'))),
    messages,
  };
}));
