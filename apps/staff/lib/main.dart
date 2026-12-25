import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:web/web.dart' as web;

import 'app.dart';
import 'services/firebase_config.dart';
import 'services/offline_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: FirebaseConfig.options);

  // O1 — Cache local : le menu, les tables et les commandes restent
  // consultables pendant une coupure internet.
  try {
    FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
  } catch (_) {
    // Navigateur sans stockage local (navigation privée…) : on continue sans cache.
  }

  if (FirebaseConfig.useEmulators) {
    // Les émulateurs écoutent sur 127.0.0.1 (pas "localhost", qui peut
    // pointer vers ::1 sur macOS).
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
    FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
        .useFunctionsEmulator('127.0.0.1', 5001);
  }

  // Langue : celle choisie sur cet appareil ; sinon la langue officielle du
  // pays (navigateur, puis pays de l'entreprise après connexion).
  LanguagePrefs.read = (key) => web.window.localStorage.getItem(key);
  LanguagePrefs.write = (key, value) => web.window.localStorage.setItem(key, value);
  appLanguage.value = pickLanguage(
    saved: LanguagePrefs.savedChoice,
    browser: web.window.navigator.language,
  );

  LocalOrderQueue.instance.start();
  runApp(const StaffApp());
}
