import 'package:flutter_test/flutter_test.dart';
import 'package:resto_staff/pages/cashier_page.dart';

void main() {
  test('chaque commande va dans la bonne colonne de la caisse', () {
    expect(cashierColumnOf({'status': 'new'}), CashierColumn.toPay);
    expect(cashierColumnOf({'status': 'ready', 'paymentStatus': 'unpaid'}), CashierColumn.toPay);
    expect(cashierColumnOf({'status': 'served', 'paymentStatus': 'partially_paid'}), CashierColumn.toPay);
    expect(cashierColumnOf({'status': 'served', 'paymentStatus': 'paid'}), CashierColumn.paid);
    expect(cashierColumnOf({'status': 'served', 'paymentStatus': 'refunded'}), CashierColumn.refunded);
    expect(cashierColumnOf({'status': 'cancelled', 'paymentStatus': 'partially_refunded'}),
        CashierColumn.refunded);
    expect(cashierColumnOf({'status': 'cancelled', 'paymentStatus': 'unpaid'}), CashierColumn.other);
    expect(cashierColumnOf({'status': 'served', 'paymentStatus': 'inconnu'}), CashierColumn.other);
  });
}
