import 'package:flutter_test/flutter_test.dart';
import 'package:resto_staff/services/catalog.dart';
import 'package:resto_staff/services/money.dart';
import 'package:resto_staff/services/session.dart';

void main() {
  test('tous les rôles du MVP ont un libellé en français', () {
    for (final role in [
      'super_admin', 'company_admin', 'owner', 'manager', 'server', 'cook', 'cashier'
    ]) {
      expect(roleLabels[role], isNotNull, reason: role);
    }
  });

  test('montants en GNF sans décimales, avec séparateur de milliers', () {
    expect(formatMoney(45000, 'GNF'), '45\u202F000 GNF');
    expect(formatMoney(1250000, 'GNF'), '1\u202F250\u202F000 GNF');
    expect(formatMoney(500, 'XOF'), '500 XOF');
  });

  test('lecture des montants saisis', () {
    expect(parseMoney('45 000'), 45000);
    expect(parseMoney('45000'), 45000);
    expect(parseMoney('-5'), isNull);
    expect(parseMoney('abc'), isNull);
  });

  test('les 14 allergènes réglementaires sont présents', () {
    expect(allergenLabels.length, 14);
  });

  test('validation des groupes d\'options', () {
    final ok = OptionGroup(name: 'Sauce', min: 1, max: 1, options: [
      OptionChoice(name: 'Arachide'),
      OptionChoice(name: 'Feuille', price: 5000),
    ]);
    expect(ok.validate(), isNull);
    expect(ok.required, isTrue);

    final tooMany = OptionGroup(name: 'Sauce', min: 0, max: 3, options: [OptionChoice(name: 'A')]);
    expect(tooMany.validate(), isNotNull);

    final noName = OptionGroup(name: ' ', options: [OptionChoice(name: 'A')]);
    expect(noName.validate(), isNotNull);
  });
}
