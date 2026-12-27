import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';

void main() {
  final doc = <String, dynamic>{
    'name': 'Thiep',
    'price': 50000,
    'promoPrice': 40000,
    'promoFrom': '2026-12-20',
    'promoUntil': '2026-12-31',
    'available': true,
    'status': 'active',
    'imageUrl': 'https://firebasestorage.googleapis.com/v0/b/x/o/p.jpg',
  };

  test('promo appliquée pendant la période, même règle que le serveur', () {
    final p = MenuProduct.fromMap('p1', doc, today: '2026-12-25');
    expect(p.promoActive, isTrue);
    expect(p.effectivePrice, 40000);
    expect(p.imageUrl, isNotNull);
  });

  test('prix normal avant et après la période', () {
    expect(MenuProduct.fromMap('p1', doc, today: '2026-12-19').effectivePrice, 50000);
    expect(MenuProduct.fromMap('p1', doc, today: '2027-01-01').effectivePrice, 50000);
  });

  test('étiquette de réduction', () {
    expect(discountLabel(50000, 40000), '-20 %');
  });
}
