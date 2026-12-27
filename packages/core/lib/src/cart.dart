import 'dart:math';

import 'package:flutter/foundation.dart';

import 'catalog.dart';
import 'countries.dart';
import 'i18n.dart';

/// Un produit du menu tel que l'affiche l'écran de commande.
class MenuProduct {
  MenuProduct({
    required this.id,
    required this.name,
    required this.description,
    required this.categoryId,
    required this.price,
    required this.promoPrice,
    required this.available,
    required this.allergens,
    required this.optionGroups,
    required this.maxQuantity,
    this.imageUrl,
    this.promoLabel,
    this.promoActive = false,
  });

  final String id;
  final String name;
  final String description;
  final String categoryId;
  final int price;
  final int? promoPrice;
  final bool available;
  final List<String> allergens;
  final List<OptionGroup> optionGroups;
  final int maxQuantity;

  /// Photo du produit (stockage de l'établissement).
  final String? imageUrl;

  /// Libellé de l'offre (ex. « Offre de la semaine »), facultatif.
  final String? promoLabel;

  /// Vrai si l'offre est valable aujourd'hui (même règle que le serveur).
  final bool promoActive;

  /// Prix appliqué : le prix promo si l'offre est valable aujourd'hui.
  int get effectivePrice => promoActive ? promoPrice! : price;

  /// Règle commune avec le serveur (functions/src/domain/orders.ts).
  static bool isPromoActive(Map<String, dynamic> d, String today) {
    final price = (d['price'] as num?)?.toInt() ?? 0;
    final promo = (d['promoPrice'] as num?)?.toInt();
    if (promo == null || promo < 0 || promo >= price) return false;
    final from = d['promoFrom'] as String?;
    final until = d['promoUntil'] as String?;
    if (from != null && from.isNotEmpty && today.compareTo(from) < 0) return false;
    if (until != null && until.isNotEmpty && today.compareTo(until) > 0) return false;
    return true;
  }

  /// [today] : jour d'activité de l'établissement (AAAA-MM-JJ).
  static MenuProduct fromMap(String id, Map<String, dynamic> d, {String? today}) => MenuProduct(
        id: id,
        // Nom et description dans la langue du client, si le restaurant les a traduits.
        name: localizedField(d, 'name'),
        description: localizedField(d, 'description'),
        categoryId: '${d['categoryId'] ?? ''}',
        price: (d['price'] as num?)?.toInt() ?? 0,
        promoPrice: (d['promoPrice'] as num?)?.toInt(),
        available: d['available'] == true && d['status'] == 'active',
        allergens: [...(d['allergens'] as List? ?? const []).whereType<String>()],
        optionGroups: [
          for (final g in (d['optionGroups'] as List? ?? const []))
            if (g is Map) OptionGroup.fromMap(Map<String, dynamic>.from(g)),
        ],
        maxQuantity: (d['maxQuantity'] as num?)?.toInt() ?? 50,
        imageUrl: d['imageUrl'] as String?,
        promoLabel: d['promoLabel'] as String?,
        promoActive: isPromoActive(d, today ?? businessDayKey(DateTime.now().toUtc(), null)),
      );
}

/// Un choix d'option retenu par le client.
class ChosenOption {
  const ChosenOption({required this.group, required this.name, required this.price});
  final String group;
  final String name;
  final int price;
}

/// Une ligne du panier.
class CartLine {
  CartLine({
    required this.product,
    required this.options,
    required this.quantity,
    this.note,
  });

  final MenuProduct product;
  final List<ChosenOption> options;
  int quantity;
  final String? note;

  int get unitPrice =>
      product.effectivePrice + options.fold<int>(0, (sum, o) => sum + o.price);
  int get lineTotal => unitPrice * quantity;

  /// Même produit, mêmes options, même note : les lignes se regroupent.
  String get signature => [
        product.id,
        for (final o in options) '${o.group}=${o.name}',
        note ?? '',
      ].join('|');

  /// Format attendu par la Cloud Function createOrder.
  Map<String, dynamic> toItem() {
    final byGroup = <String, List<String>>{};
    for (final o in options) {
      byGroup.putIfAbsent(o.group, () => []).add(o.name);
    }
    return {
      'productId': product.id,
      'quantity': quantity,
      'selections': [
        for (final e in byGroup.entries) {'group': e.key, 'choices': e.value},
      ],
      if (note != null && note!.isNotEmpty) 'note': note,
    };
  }
}

/// Panier. Le total affiché est recalculé par le serveur à la commande.
class Cart extends ChangeNotifier {
  final List<CartLine> _lines = [];
  String _idempotencyKey = newIdempotencyKey();

  List<CartLine> get lines => List.unmodifiable(_lines);
  bool get isEmpty => _lines.isEmpty;
  int get total => _lines.fold<int>(0, (sum, l) => sum + l.lineTotal);
  int get itemCount => _lines.fold<int>(0, (sum, l) => sum + l.quantity);

  /// Clé unique de la commande en cours : renvoyer deux fois la même
  /// commande (double clic, réseau lent) ne crée pas de doublon.
  String get idempotencyKey => _idempotencyKey;

  void add(CartLine line) {
    for (final existing in _lines) {
      if (existing.signature == line.signature) {
        existing.quantity = min(existing.quantity + line.quantity, line.product.maxQuantity);
        _changed();
        return;
      }
    }
    _lines.add(line);
    _changed();
  }

  void setQuantity(CartLine line, int quantity) {
    if (quantity <= 0) {
      _lines.remove(line);
    } else {
      line.quantity = min(quantity, line.product.maxQuantity);
    }
    _changed();
  }

  /// Après une commande réussie : panier vidé, nouvelle clé.
  void clear() {
    _lines.clear();
    _idempotencyKey = newIdempotencyKey();
    notifyListeners();
  }

  // Le contenu change : une nouvelle commande, donc une nouvelle clé.
  void _changed() {
    _idempotencyKey = newIdempotencyKey();
    notifyListeners();
  }
}

String newIdempotencyKey() {
  const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final random = Random.secure();
  return List.generate(24, (_) => chars[random.nextInt(chars.length)]).join();
}
