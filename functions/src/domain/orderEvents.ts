/**
 * Effets d'une commande sur la fidélité, décidés à partir de son état
 * avant / après (fonction pure, testée).
 */
export interface OrderState {
  status?: string;
  paymentStatus?: string;
  customerUid?: string | null;
  discount?: { couponId?: string } | null;
  couponReleased?: boolean;
  customerCounted?: boolean;
}

export interface OrderEffects {
  /** Annulée sans paiement : le coupon redevient utilisable. */
  releaseCoupon: boolean;
  /** Payée : statistiques du client et parrainage éventuel. */
  countForCustomer: boolean;
}

export function orderEffects(before: OrderState, after: OrderState): OrderEffects {
  const becameCancelled = before.status !== 'cancelled' && after.status === 'cancelled';
  const becamePaid = before.paymentStatus !== 'paid' && after.paymentStatus === 'paid';
  return {
    releaseCoupon: becameCancelled && Boolean(after.discount?.couponId)
      && !after.couponReleased && after.paymentStatus !== 'paid',
    countForCustomer: becamePaid && Boolean(after.customerUid) && !after.customerCounted,
  };
}
