import 'dart:js_interop';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Navigateur : impression de la page (ticket, QR codes).
Future<void> printPage(BuildContext context) async {
  web.window.print();
}

/// Navigateur : téléchargement d'un fichier (extraction Excel ou PDF).
Future<void> saveFile(BuildContext context, Uint8List bytes, String fileName, String mimeType) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(link);
  link.click();
  link.remove();
  web.URL.revokeObjectURL(url);
}

/// Navigateur : notification système (nouveau message d'un client), si
/// l'utilisateur l'a autorisée. Sans autorisation, rien ne s'affiche.
Future<void> requestNotificationPermission() async {
  try {
    if (web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (_) {}
}

void showSystemNotification(String title, String body) {
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification(title, web.NotificationOptions(body: body, tag: 'resto-messages'));
    }
  } catch (_) {}
}
