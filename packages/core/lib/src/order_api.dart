import 'package:cloud_functions/cloud_functions.dart';

import 'cart.dart';

/// Région des Cloud Functions (identique côté serveur).
const String functionsRegion = 'europe-west1';

class OrderResult {
  OrderResult({required this.orderId, required this.displayNumber, required this.total});
  final String orderId;
  final String displayNumber;
  final int total;
}

class OrderException implements Exception {
  OrderException(this.message, {this.serverTotal});
  final String message;

  /// Renseigné quand les prix ont changé : le nouveau total calculé par le serveur.
  final int? serverTotal;

  @override
  String toString() => message;
}

/// Envoie le panier à la Cloud Function createOrder.
Future<OrderResult> placeOrder({
  required String companyId,
  required String restaurantId,
  required Cart cart,
  required String channel, // 'qr' | 'waiter' | 'kiosk'
  required String orderType, // 'dine_in' | 'takeaway'
  String? tableLabel,
  String? customerName,
  String? note,
}) async {
  try {
    final result = await FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable('createOrder')
        .call(<String, dynamic>{
      'companyId': companyId,
      'restaurantId': restaurantId,
      'channel': channel,
      'orderType': orderType,
      if (tableLabel != null && tableLabel.isNotEmpty) 'tableLabel': tableLabel,
      if (customerName != null && customerName.isNotEmpty) 'customerName': customerName,
      if (note != null && note.isNotEmpty) 'note': note,
      'idempotencyKey': cart.idempotencyKey,
      'expectedTotal': cart.total,
      'items': [for (final l in cart.lines) l.toItem()],
    });
    final data = Map<String, dynamic>.from(result.data as Map);
    return OrderResult(
      orderId: '${data['orderId']}',
      displayNumber: '${data['displayNumber']}',
      total: (data['total'] as num).toInt(),
    );
  } on FirebaseFunctionsException catch (e) {
    final details = e.details;
    int? serverTotal;
    final messages = <String>[e.message ?? 'Commande impossible (${e.code}).'];
    if (details is Map) {
      if (details['total'] is num) serverTotal = (details['total'] as num).toInt();
      if (details['details'] is List) {
        messages.addAll((details['details'] as List).map((x) => '$x'));
      }
    }
    throw OrderException(messages.join('\n'), serverTotal: serverTotal);
  }
}
