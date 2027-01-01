import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'app.dart';
import 'services/firebase_config.dart';
import 'services/offline_queue.dart';
import 'services/prefs.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: FirebaseConfig.options);

  // Sécurité : App Check prouve aux serveurs que les appels viennent bien de
  // NOS applications (reCAPTCHA v3 dans le navigateur, Play Integrity sur
  // Android, DeviceCheck sur iPhone). Clé fournie à la construction : --dart-define=RECAPTCHA_SITE_KEY=…
  const recaptchaKey = String.fromEnvironment('RECAPTCHA_SITE_KEY');
  if (!FirebaseConfig.useEmulators && (!kIsWeb || recaptchaKey.isNotEmpty)) {
    await FirebaseAppCheck.instance.activate(
      providerWeb: recaptchaKey.isEmpty ? null : ReCaptchaV3Provider(recaptchaKey),
      providerAndroid: const AndroidPlayIntegrityProvider(),
      providerApple: const AppleDeviceCheckProvider(),
    );
  }

  // O1 — Cache local : le menu, les tables et les commandes restent
  // consultables pendant une coupure internet.
  try {
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
  } catch (_) {
    // Navigateur sans stockage local (navigation privée…) : on continue sans cache.
  }

  if (FirebaseConfig.useEmulators) {
    // 127.0.0.1 dans le navigateur (pas "localhost", qui peut pointer vers
    // ::1 sur macOS) ; 10.0.2.2 depuis l'émulateur Android.
    final host = FirebaseConfig.emulatorHost;
    await FirebaseAuth.instance.useAuthEmulator(host, 9099);
    FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
    FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
        .useFunctionsEmulator(host, 5001);
    // Photos des produits.
    await FirebaseStorage.instance.useStorageEmulator(host, 9199);
  }

  // Langue : celle choisie sur cet appareil ; sinon la langue officielle du
  // pays (navigateur, puis pays de l'entreprise après connexion).
  await Prefs.init();
  LanguagePrefs.read = Prefs.get;
  LanguagePrefs.write = Prefs.set;
  appLanguage.value = pickLanguage(
    saved: LanguagePrefs.savedChoice,
    // Réglage de langue et de pays de l'appareil (navigateur ou téléphone).
    browser: WidgetsBinding.instance.platformDispatcher.locale.toLanguageTag(),
  );

  LocalOrderQueue.instance.start();
  runApp(const StaffApp());
}
