import 'package:cloud_functions/cloud_functions.dart';

import 'cart.dart';
import 'i18n.dart';

/// Région des Cloud Functions (identique côté serveur).
const String functionsRegion = 'europe-west1';

class OrderResult {
  OrderResult({required this.orderId, required this.displayNumber, required this.total});
  final String orderId;
  final String displayNumber;
  final int total;
}

class OrderException implements Exception {
  OrderException(this.message, {this.serverTotal, this.code});
  final String message;

  /// Renseigné quand les prix ont changé : le nouveau total calculé par le serveur.
  final int? serverTotal;

  /// Code d'erreur Firebase (ex. « unavailable » quand le réseau est coupé).
  final String? code;

  /// Erreur de réseau : la commande peut être renvoyée plus tard sans risque
  /// de doublon, grâce à sa clé d'idempotence.
  bool get isNetworkError =>
      code == 'unavailable' || code == 'deadline-exceeded' || code == 'network';

  @override
  String toString() => message;
}

/// Prépare les données envoyées à createOrder (aussi utilisées hors ligne).
Map<String, dynamic> buildOrderPayload({
  required String companyId,
  required String restaurantId,
  required Cart cart,
  required String channel, // 'qr' | 'waiter' | 'kiosk'
  required String orderType, // 'dine_in' | 'takeaway'
  String? tableLabel,
  String? customerName,
  String? note,
  CouponQuote? coupon,
}) {
  return <String, dynamic>{
    'companyId': companyId,
    'restaurantId': restaurantId,
    'channel': channel,
    'orderType': orderType,
    if (tableLabel != null && tableLabel.isNotEmpty) 'tableLabel': tableLabel,
    if (customerName != null && customerName.isNotEmpty) 'customerName': customerName,
    if (note != null && note.isNotEmpty) 'note': note,
    'idempotencyKey': cart.idempotencyKey,
    // Avec un code promo, le total attendu est celui après réduction.
    'expectedTotal': coupon == null ? cart.total : cart.total - coupon.discount,
    if (coupon != null) 'couponCode': coupon.code,
    'items': [for (final l in cart.lines) l.toItem()],
  };
}

/// Envoie une commande préparée à la Cloud Function createOrder.
Future<OrderResult> sendOrderPayload(Map<String, dynamic> payload) async {
  try {
    final result = await FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable('createOrder')
        // La langue choisie : les messages d'erreur reviennent dans cette langue.
        .call(<String, dynamic>{...payload, 'lang': appLanguage.value});
    final data = Map<String, dynamic>.from(result.data as Map);
    return OrderResult(
      orderId: '${data['orderId']}',
      displayNumber: '${data['displayNumber']}',
      total: (data['total'] as num).toInt(),
    );
  } on FirebaseFunctionsException catch (e) {
    final details = e.details;
    int? serverTotal;
    final messages = <String>[e.message ?? tr('Commande impossible ({0}).', [e.code])];
    if (details is Map) {
      if (details['total'] is num) serverTotal = (details['total'] as num).toInt();
      if (details['details'] is List) {
        messages.addAll((details['details'] as List).map((x) => '$x'));
      }
    }
    throw OrderException(messages.join('\n'), serverTotal: serverTotal, code: e.code);
  } catch (e) {
    if (e is OrderException) rethrow;
    // Échec avant même d'atteindre le serveur (connexion coupée…).
    throw OrderException(tr('Connexion impossible : {0}', [e]), code: 'network');
  }
}

/// Envoie le panier à la Cloud Function createOrder.
Future<OrderResult> placeOrder({
  required String companyId,
  required String restaurantId,
  required Cart cart,
  required String channel,
  required String orderType,
  String? tableLabel,
  String? customerName,
  String? note,
}) {
  return sendOrderPayload(buildOrderPayload(
    companyId: companyId,
    restaurantId: restaurantId,
    cart: cart,
    channel: channel,
    orderType: orderType,
    tableLabel: tableLabel,
    customerName: customerName,
    note: note,
  ));
}

/// Réduction d'un code promo calculée par le serveur pour le panier.
class CouponQuote {
  CouponQuote({required this.code, required this.discount, required this.subtotal, this.label});
  final String code;
  final int discount;
  final int subtotal;
  final String? label;
}

/// Activation des codes promo dans l'écran de commande (client connecté).
class CouponSupport {
  const CouponSupport({required this.hasAccount, required this.onSignIn});

  /// Vrai si le client est connecté avec un compte (pas en anonyme).
  final bool Function() hasAccount;

  /// Ouvre la connexion / création de compte.
  final Future<void> Function() onSignIn;
}

/// Demande au serveur la réduction d'un code promo sur le panier.
Future<CouponQuote> previewCoupon({
  required String companyId,
  required String restaurantId,
  required Cart cart,
  required String code,
}) async {
  try {
    final result = await FirebaseFunctions.instanceFor(region: functionsRegion)
        .httpsCallable('previewCoupon')
        .call(<String, dynamic>{
      'companyId': companyId,
      'restaurantId': restaurantId,
      'code': code.trim().toUpperCase(),
      'items': [
        for (final l in cart.lines)
          {
            'productId': l.toItem()['productId'],
            'quantity': l.toItem()['quantity'],
            'selections': l.toItem()['selections'] ?? const [],
          }
      ],
      'lang': appLanguage.value,
    });
    final d = Map<String, dynamic>.from(result.data as Map);
    return CouponQuote(
      code: '${d['code']}',
      discount: (d['discount'] as num).toInt(),
      subtotal: (d['subtotal'] as num).toInt(),
      label: d['label'] as String?,
    );
  } on FirebaseFunctionsException catch (e) {
    throw OrderException(e.message ?? tr('Code promo refusé.'), code: e.code);
  }
}

/// Libellés des coupons créés automatiquement (parrainage), traduits.
String couponLabel(String label) => switch (label) {
      'Bienvenue (parrainage)' => tr('Bienvenue (parrainage)'),
      'Merci pour votre parrainage' => tr('Merci pour votre parrainage'),
      _ => label,
    };
