import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:web/web.dart' as web;

import 'client_app.dart';
import 'firebase_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: FirebaseConfig.options);

  // Sécurité : App Check (reCAPTCHA v3) prouve que les commandes viennent bien
  // de ce site, et non d'un robot. Clé : --dart-define=RECAPTCHA_SITE_KEY=…
  const recaptchaKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
  if (!FirebaseConfig.useEmulators && recaptchaKey.isNotEmpty) {
    await FirebaseAppCheck.instance.activate(providerWeb: ReCaptchaV3Provider(recaptchaKey));
  }

  if (FirebaseConfig.useEmulators) {
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
    FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
        .useFunctionsEmulator('127.0.0.1', 5001);
  }

  // Le client ne crée pas de compte : une session anonyme suffit pour
  // envoyer une commande et suivre SA commande.
  if (FirebaseAuth.instance.currentUser == null) {
    await FirebaseAuth.instance.signInAnonymously();
  }

  // Langue : ?lang=en dans le lien (écran public…), sinon le choix fait sur
  // cet appareil, sinon la langue officielle du pays de l'établissement.
  final params = Uri.base.queryParameters;
  LanguagePrefs.read = (key) => web.window.localStorage.getItem(key);
  LanguagePrefs.write = (key, value) => web.window.localStorage.setItem(key, value);
  String? country;
  final companyId = params['c'];
  final restaurantId = params['r'];
  if (companyId != null && restaurantId != null) {
    try {
      final snap = await FirebaseFirestore.instance
          .collection('companies')
          .doc(companyId)
          .collection('restaurants')
          .doc(restaurantId)
          .get();
      country = countryOfRestaurant(snap.data())?.code;
    } catch (_) {
      // Établissement introuvable : l'écran l'indiquera ; langue par défaut.
    }
  }
  final forced = params['lang'];
  appLanguage.value = pickLanguage(
    saved: forced ?? LanguagePrefs.savedChoice,
    country: country,
    browser: web.window.navigator.language,
  );

  // Pages de paiement sécurisées des prestataires : nouvel onglet.
  openExternalUrl = (url) => web.window.open(url, '_blank');
  runApp(ClientApp(params: params, askLanguage: forced == null));
}
