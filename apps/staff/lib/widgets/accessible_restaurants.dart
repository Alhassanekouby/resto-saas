import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/session.dart';

typedef RestaurantDoc = DocumentSnapshot<Map<String, dynamic>>;

/// Fournit la liste des établissements que l'utilisateur peut voir :
/// tous pour l'administrateur et le propriétaire, les siens pour les autres.
class AccessibleRestaurants extends StatefulWidget {
  const AccessibleRestaurants({
    super.key,
    required this.session,
    required this.company,
    required this.builder,
  });

  final Session session;
  final DocumentReference<Map<String, dynamic>> company;
  final Widget Function(BuildContext context, List<RestaurantDoc> restaurants) builder;

  @override
  State<AccessibleRestaurants> createState() => _AccessibleRestaurantsState();
}

class _AccessibleRestaurantsState extends State<AccessibleRestaurants> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>>? _all =
      widget.session.canManageCompany
          ? widget.company.collection('restaurants').orderBy('name').snapshots()
          : null;

  late final Future<List<RestaurantDoc>>? _own = widget.session.canManageCompany
      ? null
      : Future.wait([
          for (final id in widget.session.restaurantIds)
            widget.company.collection('restaurants').doc(id).get(),
        ]);

  @override
  Widget build(BuildContext context) {
    final all = _all;
    if (all != null) {
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: all,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          // Copie typée : la liste d'origine est une List<QueryDocumentSnapshot>,
          // ce qui casse firstWhere(orElse: …) côté web.
          return widget.builder(context, <RestaurantDoc>[...s.data!.docs]);
        },
      );
    }
    return FutureBuilder<List<RestaurantDoc>>(
      future: _own,
      builder: (context, s) {
        if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return widget.builder(
            context, <RestaurantDoc>[...s.data!.where((d) => d.exists)]);
      },
    );
  }
}
