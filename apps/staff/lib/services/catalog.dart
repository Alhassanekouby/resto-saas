/// Référentiels du catalogue (doivent correspondre à firestore.rules).

/// Les 14 allergènes réglementaires.
const Map<String, String> allergenLabels = {
  'gluten': 'Gluten',
  'crustaces': 'Crustacés',
  'oeufs': 'Œufs',
  'poisson': 'Poisson',
  'arachides': 'Arachides',
  'soja': 'Soja',
  'lait': 'Lait',
  'fruits_a_coque': 'Fruits à coque',
  'celeri': 'Céleri',
  'moutarde': 'Moutarde',
  'sesame': 'Sésame',
  'sulfites': 'Sulfites',
  'lupin': 'Lupin',
  'mollusques': 'Mollusques',
};

/// Postes de préparation (cahier des charges, module 06).
const Map<String, String> stationLabels = {
  'cuisine_chaude': 'Cuisine chaude',
  'grillades': 'Grillades',
  'pizzas': 'Pizzas',
  'salades': 'Salades',
  'desserts': 'Desserts',
  'boissons': 'Boissons',
  'emballage': 'Emballage',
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
    if (name.trim().isEmpty) return 'Chaque groupe d\'options doit avoir un nom.';
    if (options.isEmpty) return 'Le groupe « $name » n\'a aucun choix.';
    if (min < 0 || max < 1 || min > max) {
      return 'Groupe « $name » : le minimum doit être compris entre 0 et le maximum.';
    }
    if (max > options.length) {
      return 'Groupe « $name » : le maximum dépasse le nombre de choix.';
    }
    if (options.any((o) => o.name.trim().isEmpty || o.price < 0)) {
      return 'Groupe « $name » : chaque choix doit avoir un nom et un prix positif ou nul.';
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
