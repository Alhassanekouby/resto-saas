import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase_options.dart';

/// Configuration Firebase.
///
/// - `flutter run` (développement) : émulateurs locaux, projet « demo- »,
///   aucune donnée réelle.
/// - `flutter build` (production) : votre projet Firebase, avec les
///   identifiants écrits par `flutterfire configure` dans firebase_options.dart.
/// On peut forcer l'un ou l'autre avec --dart-define=USE_EMULATORS=true|false.
class FirebaseConfig {
  static const bool useEmulators =
      bool.fromEnvironment('USE_EMULATORS', defaultValue: !kReleaseMode);

  static const String functionsRegion = 'europe-west1';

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
      useEmulators ? _demoOptions : DefaultFirebaseOptions.currentPlatform;
}
