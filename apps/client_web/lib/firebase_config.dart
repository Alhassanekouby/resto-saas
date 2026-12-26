import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase_options_dev.dart' as dev;
import 'firebase_options_prod.dart' as prod;

/// Configuration Firebase.
///
/// - `flutter run` (développement) : émulateurs locaux, projet « demo- »,
///   aucune donnée réelle.
/// - `flutter build` (production) : votre projet Firebase, avec les
///   identifiants écrits par `flutterfire configure` dans firebase_options.dart.
/// On peut forcer l'un ou l'autre avec --dart-define=USE_EMULATORS=true|false.
///
/// Deux projets Firebase : `saas-resto-dev` (tests) et `saas-resto-prod`
/// (restaurants réels). Choix à la construction : --dart-define=ENV=prod
/// (par défaut : dev).
class FirebaseConfig {
  static const bool useEmulators =
      bool.fromEnvironment('USE_EMULATORS', defaultValue: !kReleaseMode);

  static const String functionsRegion = 'europe-west1';

  /// Environnement en ligne : 'dev' ou 'prod'.
  static const String environment = String.fromEnvironment('ENV', defaultValue: 'dev');
  static bool get isProd => environment == 'prod';

  static const FirebaseOptions _demoOptions = FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:web:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-resto-saas',
    authDomain: 'demo-resto-saas.firebaseapp.com',
    storageBucket: 'demo-resto-saas.appspot.com',
  );

  /// Options utilisées au démarrage.
  static FirebaseOptions get options =>
      useEmulators
          ? _demoOptions
          : (isProd
              ? prod.DefaultFirebaseOptions.currentPlatform
              : dev.DefaultFirebaseOptions.currentPlatform);
}
