import 'package:firebase_core/firebase_core.dart';

/// Configuration Firebase.
///
/// Pendant le développement, l'application parle uniquement aux
/// émulateurs locaux, avec un projet « demo- » : aucune donnée réelle,
/// aucun compte Firebase nécessaire.
///
/// Pour la production, ces valeurs seront générées par
/// `flutterfire configure` et l'application lancée avec
/// `--dart-define=USE_EMULATORS=false`.
class FirebaseConfig {
  static const bool useEmulators =
      bool.fromEnvironment('USE_EMULATORS', defaultValue: true);

  static const String functionsRegion = 'europe-west1';

  static const FirebaseOptions options = FirebaseOptions(
    apiKey: 'demo-api-key',
    appId: '1:000000000000:web:0000000000000000',
    messagingSenderId: '000000000000',
    projectId: 'demo-resto-saas',
    authDomain: 'demo-resto-saas.firebaseapp.com',
    storageBucket: 'demo-resto-saas.appspot.com',
  );
}
