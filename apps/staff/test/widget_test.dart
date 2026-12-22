import 'package:flutter_test/flutter_test.dart';
import 'package:resto_staff/services/session.dart';

void main() {
  test('tous les rôles du MVP ont un libellé en français', () {
    for (final role in [
      'super_admin', 'company_admin', 'owner', 'manager', 'server', 'cook', 'cashier'
    ]) {
      expect(roleLabels[role], isNotNull, reason: role);
    }
  });
}
