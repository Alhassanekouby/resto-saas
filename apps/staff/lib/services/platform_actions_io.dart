import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// Android : l'impression passera par une imprimante de tickets Bluetooth
/// (étape suivante). En attendant, on l'indique clairement.
Future<void> printPage(BuildContext context) async {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(tr('Impression disponible depuis la version web pour le moment.')),
  ));
}

/// Android : les extractions se téléchargent depuis la version web.
Future<void> saveFile(BuildContext context, Uint8List bytes, String fileName, String mimeType) async {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(tr('Extraction disponible depuis la version web pour le moment.')),
  ));
}

/// Android : les notifications système passeront par Firebase Cloud
/// Messaging ; en attendant, l'alerte s'affiche dans l'application.
Future<void> requestNotificationPermission() async {}

void showSystemNotification(String title, String body) {}
