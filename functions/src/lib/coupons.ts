import { DocumentReference, Transaction } from 'firebase-admin/firestore';
import { HttpsError } from 'firebase-functions/v2/https';
import { CouponDoc, normalizeCode } from '../domain/loyalty';

/** Retrouve un coupon par son code (index companies/{c}/coupon_codes/{CODE}). */
export async function findCoupon(
  tx: Transaction, companyRef: DocumentReference, rawCode: string,
): Promise<{ ref: DocumentReference; coupon: CouponDoc }> {
  const code = normalizeCode(rawCode);
  const index = await tx.get(companyRef.collection('coupon_codes').doc(code));
  if (!index.exists) throw new HttpsError('not-found', 'Code promo inconnu.');
  const ref = companyRef.collection('coupons').doc(String(index.get('couponId')));
  const snap = await tx.get(ref);
  if (!snap.exists) throw new HttpsError('not-found', 'Code promo inconnu.');
  return { ref, coupon: { id: snap.id, ...(snap.data() as Omit<CouponDoc, 'id'>) } };
}

/** Réserve un code unique (coupon ou parrainage) en essayant plusieurs tirages. */
export async function freeCode(
  tx: Transaction, collection: FirebaseFirestore.CollectionReference, make: () => string,
): Promise<string> {
  for (let i = 0; i < 8; i++) {
    const code = make();
    const snap = await tx.get(collection.doc(code));
    if (!snap.exists) return code;
  }
  throw new HttpsError('aborted', 'Réessayez dans un instant.');
}
