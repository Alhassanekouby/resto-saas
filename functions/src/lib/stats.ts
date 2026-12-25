import { DocumentReference, FieldValue, Transaction } from 'firebase-admin/firestore';
import { Delta } from '../domain/stats';

function toIncrements(d: Delta): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [k, v] of Object.entries(d)) {
    if (typeof v === 'number') out[k] = FieldValue.increment(v);
    else if (typeof v === 'string') out[k] = v;
    else out[k] = toIncrements(v);
  }
  return out;
}

/** Ajoute un delta au document de statistiques du jour (dans la transaction). */
export function addDailyStats(tx: Transaction, restaurantRef: DocumentReference, day: string, delta: Delta): void {
  const ref = restaurantRef.collection('daily_stats').doc(day);
  tx.set(ref, {
    ...toIncrements(delta),
    date: day,
    restaurantId: restaurantRef.id,
    companyId: restaurantRef.parent.parent!.id,
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
}
