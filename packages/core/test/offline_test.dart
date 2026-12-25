import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';

void main() {
  test('une commande hors ligne survit à l\'enregistrement sur l\'appareil', () {
    final order = PendingOrder(
      payload: {'idempotencyKey': 'ABCDEFGHIJKLMNOPQRST1234', 'items': [{'productId': 'p1', 'quantity': 2}]},
      label: 'Table 5 · 2 article(s)',
      total: 88000,
      currency: 'GNF',
      createdAt: DateTime.utc(2026, 12, 24, 19),
    );
    final copy = PendingOrder.fromJson(order.toJson());
    expect(copy.id, 'ABCDEFGHIJKLMNOPQRST1234');
    expect(copy.total, 88000);
    expect(copy.payload['items'], isA<List>());
    expect(copy.failed, isFalse);
  });

  test('seules les erreurs de réseau autorisent un nouvel envoi', () {
    expect(OrderException('x', code: 'unavailable').isNetworkError, isTrue);
    expect(OrderException('x', code: 'network').isNetworkError, isTrue);
    expect(OrderException('x', code: 'failed-precondition').isNetworkError, isFalse);
  });
}
