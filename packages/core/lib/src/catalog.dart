import 'i18n.dart';

// Référentiels du catalogue (doivent correspondre à firestore.rules).

/// Les 14 allergènes réglementaires.
Map<String, String> get allergenLabels => {
  'gluten': tr('Gluten'),
  'crustaces': tr('Crustacés'),
  'oeufs': 'Œufs',
  'poisson': tr('Poisson'),
  'arachides': tr('Arachides'),
  'soja': tr('Soja'),
  'lait': tr('Lait'),
  'fruits_a_coque': tr('Fruits à coque'),
  'celeri': tr('Céleri'),
  'moutarde': tr('Moutarde'),
  'sesame': tr('Sésame'),
  'sulfites': tr('Sulfites'),
  'lupin': tr('Lupin'),
  'mollusques': tr('Mollusques'),
};

/// Postes de préparation (cahier des charges, module 06).
Map<String, String> get stationLabels => {
  'cuisine_chaude': tr('Cuisine chaude'),
  'grillades': tr('Grillades'),
  'pizzas': tr('Pizzas'),
  'salades': tr('Salades'),
  'desserts': tr('Desserts'),
  'boissons': tr('Boissons'),
  'emballage': tr('Emballage'),
};

/// Un groupe d'options d'un produit (taille, sauce, suppléments...).
class OptionGroup {
  OptionGroup({
    required this.name,
    this.min = 0,
    this.max = 1,
    List<OptionChoice>? options,
  }) : options = options ?? [];

  String name;
  int min;
  int max;
  final List<OptionChoice> options;

  bool get required => min > 0;

  Map<String, dynamic> toMap() => {
        'name': name,
        'required': required,
        'min': min,
        'max': max,
        'options': [for (final o in options) o.toMap()],
      };

  static OptionGroup fromMap(Map<String, dynamic> m) => OptionGroup(
        name: '${m['name'] ?? ''}',
        min: (m['min'] as num?)?.toInt() ?? 0,
        max: (m['max'] as num?)?.toInt() ?? 1,
        options: [
          for (final o in (m['options'] as List? ?? const []))
            if (o is Map) OptionChoice.fromMap(Map<String, dynamic>.from(o)),
        ],
      );

  /// Message d'erreur, ou null si le groupe est cohérent.
  String? validate() {
    if (name.trim().isEmpty) return tr('Chaque groupe d\'options doit avoir un nom.');
    if (options.isEmpty) return tr('Le groupe « {0} » n\'a aucun choix.', [name]);
    if (min < 0 || max < 1 || min > max) {
      return tr('Groupe « {0} » : le minimum doit être compris entre 0 et le maximum.', [name]);
    }
    if (max > options.length) {
      return tr('Groupe « {0} » : le maximum dépasse le nombre de choix.', [name]);
    }
    if (options.any((o) => o.name.trim().isEmpty || o.price < 0)) {
      return tr('Groupe « {0} » : chaque choix doit avoir un nom et un prix positif ou nul.', [name]);
    }
    return null;
  }
}

class OptionChoice {
  OptionChoice({required this.name, this.price = 0, this.available = true});
  String name;
  int price;
  bool available;

  Map<String, dynamic> toMap() => {'name': name, 'price': price, 'available': available};

  static OptionChoice fromMap(Map<String, dynamic> m) => OptionChoice(
        name: '${m['name'] ?? ''}',
        price: (m['price'] as num?)?.toInt() ?? 0,
        available: m['available'] != false,
      );
}
