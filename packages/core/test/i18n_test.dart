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

  test('sans choix : langue officielle du pays', () {
    expect(pickLanguage(country: 'GH'), 'en');
    expect(pickLanguage(country: 'CV', browser: 'fr-FR'), 'pt');
    expect(pickLanguage(country: 'SN', browser: 'en-US'), 'fr');
    expect(pickLanguage(browser: 'fr-NG'), 'en'); // navigateur réglé sur le Nigeria
    expect(pickLanguage(saved: 'es', country: 'GH'), 'es'); // le choix de l'utilisateur prime
  });

  test('16 pays d\'Afrique de l\'Ouest, chacun avec drapeau et langue', () {
    expect(westAfricanCountries.length, 16);
    for (final c in westAfricanCountries) {
      expect(supportedLanguages, contains(c.language));
      expect(c.flag.runes.length, 2);
      expect(c.names.keys.toSet(), supportedLanguages.toSet());
    }
    expect(countryOfRestaurant({'timezone': 'Africa/Accra'})!.code, 'GH');
    expect(businessDayKey(DateTime.utc(2026, 12, 31, 23, 30), countryByCode('NG')), '2027-01-01');
    expect(businessDayKey(DateTime.utc(2026, 12, 31, 23, 30), countryByCode('SN')), '2026-12-31');
  });

  test('chaque langue a son drapeau', () {
    expect(languageFlags.keys.toSet(), supportedLanguages.toSet());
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
