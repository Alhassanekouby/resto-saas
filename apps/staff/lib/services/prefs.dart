import 'package:shared_preferences/shared_preferences.dart';

/// Petites données gardées sur l'appareil (langue, commandes hors ligne).
/// Fonctionne dans le navigateur (localStorage) comme sur Android.
class Prefs {
  Prefs._();
  static SharedPreferences? _prefs;

  /// À appeler une fois au démarrage, avant runApp.
  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static String? get(String key) => _prefs?.getString(key);

  static void set(String key, String value) {
    _prefs?.setString(key, value);
  }
}
