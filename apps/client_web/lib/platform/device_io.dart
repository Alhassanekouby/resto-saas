import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Téléphone : appli Android ou iPhone.
const bool isNativeApp = true;

SharedPreferences? _prefs;

/// À appeler une fois au démarrage, avant de lire les préférences.
Future<void> initDevice() async {
  _prefs = await SharedPreferences.getInstance();
}

/// L'appli s'ouvre sans lien : le client scanne le QR code de la table.
Map<String, String> launchParameters() => const {};

String? storageGet(String key) => _prefs?.getString(key);

void storageSet(String key, String value) {
  _prefs?.setString(key, value);
}

/// Langue du téléphone (ex. « fr-FR »).
String deviceLanguage() => ui.PlatformDispatcher.instance.locale.toLanguageTag();

/// Ouvre une page externe (paiement, carte, appel) hors de l'appli.
void openExternal(String url) {
  launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
}

/// Sur téléphone, la navigation se fait dans l'appli (voir openRestaurant).
void reloadWithParameters(Map<String, String> params) {}

void playChime() {
  SystemSound.play(SystemSoundType.alert);
}
