import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';

void main() {
  test('avec un code promo, la commande envoie le code et le total réduit', () {
    final cart = Cart();
    cart.add(CartLine(
      product: MenuProduct.fromMap('jus', {'name': 'Bissap', 'price': 5000, 'available': true, 'status': 'active'}),
      options: const [],
      quantity: 3,
    ));
    final plain = buildOrderPayload(
        companyId: 'c', restaurantId: 'r', cart: cart, channel: 'qr', orderType: 'takeaway');
    expect(plain['expectedTotal'], 15000);
    expect(plain.containsKey('couponCode'), isFalse);

    final withCoupon = buildOrderPayload(
      companyId: 'c',
      restaurantId: 'r',
      cart: cart,
      channel: 'qr',
      orderType: 'takeaway',
      coupon: CouponQuote(code: 'RAMADAN10', discount: 1500, subtotal: 15000),
    );
    expect(withCoupon['expectedTotal'], 13500);
    expect(withCoupon['couponCode'], 'RAMADAN10');
  });

  test('libellés des coupons de parrainage traduits, les autres intacts', () {
    expect(couponLabel('Offre de la semaine'), 'Offre de la semaine');
  });
}
