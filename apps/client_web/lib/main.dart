import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'client_app.dart';
import 'firebase_config.dart';
import 'platform/device.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDevice();
  await Firebase.initializeApp(options: FirebaseConfig.options);

  // Sécurité : App Check (reCAPTCHA v3) prouve que les commandes viennent bien
  // de ce site, et non d'un robot. Clé : --dart-define=RECAPTCHA_SITE_KEY=…
  const recaptchaKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
  // Sur téléphone : Play Integrity (Android) et DeviceCheck (iPhone).
  if (!FirebaseConfig.useEmulators && (isNativeApp || recaptchaKey.isNotEmpty)) {
    await FirebaseAppCheck.instance.activate(
      providerWeb: recaptchaKey.isEmpty ? null : ReCaptchaV3Provider(recaptchaKey),
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleDeviceCheckProvider(),
    );
  }

  if (FirebaseConfig.useEmulators) {
    final host = FirebaseConfig.emulatorHost;
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
        .useFunctionsEmulator(host, 5001);
  }

  // Le client ne crée pas de compte : une session anonyme suffit pour
  // envoyer une commande et suivre SA commande.
  if (FirebaseAuth.instance.currentUser == null) {
    await FirebaseAuth.instance.signInAnonymously();
  }

  // Langue : ?lang=en dans le lien (écran public…), sinon le choix fait sur
  // cet appareil, sinon la langue officielle du pays de l'établissement.
  final params = launchParameters();
  LanguagePrefs.read = storageGet;
  LanguagePrefs.write = storageSet;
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
    browser: deviceLanguage(),
  );

  // Pages de paiement sécurisées des prestataires : nouvel onglet (site)
  // ou navigateur du téléphone (appli).
  openExternalUrl = openExternal;
  runApp(ClientApp(params: params, askLanguage: forced == null));
}
