import 'package:material_ui/material_ui.dart';

import 'client_app.dart';
import 'platform/device.dart';

/// Dernier établissement ouvert dans l'appli (pour « Reprendre »).
const lastRestaurantKey = 'resto.lastRestaurant';

/// Ouvre le menu d'un établissement : rechargement du site dans le
/// navigateur, nouvel écran dans l'appli téléphone.
void openRestaurant(BuildContext context, Map<String, String> params) {
  if (!isNativeApp) {
    reloadWithParameters(params);
    return;
  }
  storageSet(lastRestaurantKey, '${params['c']}|${params['r']}');
  Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => restaurantScreen(params, askLanguage: false),
  ));
}

/// Lit le lien d'un QR code de table ou d'établissement
/// (`https://…/?c=<entreprise>&r=<établissement>&t=<table>`).
/// Renvoie null si ce n'est pas un QR code de la plateforme.
Map<String, String>? parseRestaurantLink(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || !(uri.scheme == 'https' || uri.scheme == 'http')) return null;
  final q = uri.queryParameters;
  final c = q['c'];
  final r = q['r'];
  final valid = RegExp(r'^[A-Za-z0-9_-]{1,128}$');
  if (c == null || r == null || !valid.hasMatch(c) || !valid.hasMatch(r)) return null;
  final t = q['t'];
  return {
    'c': c,
    'r': r,
    if (t != null && t.isNotEmpty && t.length <= 40) 't': t,
  };
}
