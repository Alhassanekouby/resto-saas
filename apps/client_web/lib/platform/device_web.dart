import 'package:web/web.dart' as web;

import '../chime.dart';

/// Navigateur : le site du menu.
const bool isNativeApp = false;

/// Rien à préparer : le stockage du navigateur est disponible tout de suite.
Future<void> initDevice() async {}

/// Paramètres du lien (?c=…&r=…&t=…&mode=…).
Map<String, String> launchParameters() => Uri.base.queryParameters;

String? storageGet(String key) {
  try {
    return web.window.localStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void storageSet(String key, String value) {
  try {
    web.window.localStorage.setItem(key, value);
  } catch (_) {}
}

/// Langue du navigateur (ex. « fr-FR »).
String deviceLanguage() => web.window.navigator.language;

/// Ouvre une page externe (paiement, carte, appel) dans un nouvel onglet.
void openExternal(String url) => web.window.open(url, '_blank');

/// Recharge le site sur le menu d'un autre établissement.
void reloadWithParameters(Map<String, String> params) {
  final url = Uri.base.replace(queryParameters: params, fragment: '');
  web.window.location.assign(url.toString());
}

/// Petit carillon (écran public).
void playChime() {
  web.HTMLAudioElement()
    ..src = chimeDataUri
    ..play();
}
