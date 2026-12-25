/// O1 — Mode hors ligne : une commande prise pendant une coupure internet
/// n'est pas perdue. Elle est gardée sur l'appareil puis envoyée au retour
/// de la connexion. Sa clé d'idempotence garantit qu'elle ne sera jamais
/// créée deux fois, même si l'envoi est répété.
class PendingOrder {
  PendingOrder({
    required this.payload,
    required this.label,
    required this.total,
    required this.currency,
    required this.createdAt,
    this.error,
  });

  /// Données exactes envoyées à createOrder.
  final Map<String, dynamic> payload;

  /// Texte court pour l'écran (ex. « Table 5 · 2 articles »).
  final String label;
  final int total;
  final String currency;
  final DateTime createdAt;

  /// Refus définitif du serveur (prix changés, produit retiré…). Null = en attente.
  String? error;

  String get id => '${payload['idempotencyKey']}';
  bool get failed => error != null;

  Map<String, dynamic> toJson() => {
        'payload': payload,
        'label': label,
        'total': total,
        'currency': currency,
        'createdAt': createdAt.toIso8601String(),
        if (error != null) 'error': error,
      };

  static PendingOrder fromJson(Map<String, dynamic> json) => PendingOrder(
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        label: '${json['label'] ?? ''}',
        total: (json['total'] as num?)?.toInt() ?? 0,
        currency: '${json['currency'] ?? ''}',
        createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
        error: json['error'] as String?,
      );
}

/// File d'attente des commandes hors ligne. L'implémentation (stockage sur
/// l'appareil, détection de la connexion) est fournie par l'application.
abstract class OrderQueue {
  bool get isOnline;
  Future<void> enqueue(PendingOrder order);
}
