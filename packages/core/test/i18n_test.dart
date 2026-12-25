import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';
import 'package:resto_core/src/translations.dart';

void main() {
  tearDown(() => appLanguage.value = 'fr');

  test('langue de départ : choix mémorisé, sinon navigateur, sinon français', () {
    expect(pickLanguage(saved: 'es', browser: 'en-US'), 'es');
    expect(pickLanguage(browser: 'pt-BR'), 'pt');
    expect(pickLanguage(browser: 'de-DE'), 'fr');
    expect(pickLanguage(saved: 'xx'), 'fr');
  });

  test('traduit et remplace les valeurs variables', () {
    appLanguage.value = 'en';
    expect(tr('Commande n° {0}', ['027']), 'Order no. 027');
    appLanguage.value = 'es';
    expect(tr('Caisse fermée'), 'Caja cerrada');
    appLanguage.value = 'pt';
    expect(tr('Votre panier est vide.'), 'O seu carrinho está vazio.');
  });

  test('un texte sans traduction reste en français', () {
    appLanguage.value = 'en';
    expect(tr('Texte jamais traduit'), 'Texte jamais traduit');
  });

  test('chaque langue traduit les mêmes textes', () {
    final keys = translations['en']!.keys.toSet();
    expect(translations['es']!.keys.toSet(), keys);
    expect(translations['pt']!.keys.toSet(), keys);
  });

  test('menu multilingue : traduction du restaurant, sinon texte principal', () {
    final product = {
      'name': 'Poulet braisé',
      'translations': {
        'en': {'name': 'Grilled chicken'},
        'es': {'name': ''},
      },
    };
    appLanguage.value = 'en';
    expect(localizedField(product, 'name'), 'Grilled chicken');
    appLanguage.value = 'es';
    expect(localizedField(product, 'name'), 'Poulet braisé');
    appLanguage.value = 'pt';
    expect(localizedField(product, 'name'), 'Poulet braisé');
  });
}
