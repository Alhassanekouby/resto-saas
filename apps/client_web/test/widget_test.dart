import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';

void main() {
  test('les statuts de commande sont traduits', () {
    expect(orderStatusLabels['new'], 'Reçue');
    expect(orderStatusLabels['ready'], 'Prête');
  });
}
