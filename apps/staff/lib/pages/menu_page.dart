import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../services/catalog.dart';
import '../services/money.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';
import '../widgets/product_dialog.dart';

typedef Doc = DocumentSnapshot<Map<String, dynamic>>;

/// Sprint 2 — Gestion du menu (M1) et des disponibilités (M2).
class MenuTab extends StatelessWidget {
  const MenuTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    // Administrateur et propriétaire : tous les établissements.
    if (session.canManageCompany) {
      return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: company.collection('restaurants').orderBy('name').snapshots(),
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('Erreur : ${s.error}'));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          return _MenuEditor(session: session, restaurants: s.data!.docs);
        },
      );
    }
    // Gérant : uniquement ses établissements, lus un par un.
    return FutureBuilder<List<Doc>>(
      future: Future.wait([
        for (final id in session.restaurantIds)
          company.collection('restaurants').doc(id).get(),
      ]),
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('Erreur : ${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        return _MenuEditor(
            session: session,
            restaurants: s.data!.where((d) => d.exists).toList());
      },
    );
  }
}

class _MenuEditor extends StatefulWidget {
  const _MenuEditor({required this.session, required this.restaurants});
  final Session session;
  final List<Doc> restaurants;

  @override
  State<_MenuEditor> createState() => _MenuEditorState();
}

class _MenuEditorState extends State<_MenuEditor> {
  String? _restaurantId;
  String? _categoryId;

  Doc? get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.isEmpty ? null : widget.restaurants.first;
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = _restaurant;
    if (restaurant == null) {
      return const Center(child: Text('Aucun établissement accessible.'));
    }
    final ref = restaurant.reference;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: DropdownButtonFormField<String>(
            initialValue: restaurant.id,
            decoration: const InputDecoration(labelText: 'Établissement'),
            items: [
              for (final r in widget.restaurants)
                DropdownMenuItem(
                    value: r.id,
                    child: Text('${r.data()?['name']} (${r.data()?['code']})')),
            ],
            onChanged: (id) => setState(() {
              _restaurantId = id;
              _categoryId = null;
            }),
          ),
        ),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 280,
                child: _CategoriesPanel(
                  restaurantRef: ref,
                  session: widget.session,
                  selectedId: _categoryId,
                  onSelect: (id) => setState(() => _categoryId = id),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: _categoryId == null
                    ? const Center(
                        child: Text('Choisissez ou créez une catégorie.'))
                    : _ProductsPanel(
                        key: ValueKey('${ref.id}/$_categoryId'),
                        restaurant: restaurant,
                        categoryId: _categoryId!,
                        session: widget.session,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _CategoriesPanel extends StatelessWidget {
  const _CategoriesPanel({
    required this.restaurantRef,
    required this.session,
    required this.selectedId,
    required this.onSelect,
  });

  final DocumentReference<Map<String, dynamic>> restaurantRef;
  final Session session;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  CollectionReference<Map<String, dynamic>> get _categories =>
      restaurantRef.collection('categories');

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _categories.orderBy('position').snapshots(),
      builder: (context, s) {
        if (s.hasError) return Center(child: Text('Erreur : ${s.error}'));
        if (!s.hasData) return const Center(child: CircularProgressIndicator());
        final docs = s.data!.docs;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.tonalIcon(
                onPressed: () => _create(context, docs.length + 1),
                icon: const Icon(Icons.add),
                label: const Text('Catégorie'),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final c in docs)
                    ListTile(
                      selected: c.id == selectedId,
                      title: Text('${c.data()['name']}'),
                      trailing: c.data()['active'] == false
                          ? const Text('masquée')
                          : null,
                      onTap: () => onSelect(c.id),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _create(BuildContext context, int position) async {
    final name = TextEditingController();
    final uid = session.user.uid;
    final created = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Nouvelle catégorie',
        submitLabel: 'Créer',
        fieldsBuilder: (_) => [
          requiredField(name, 'Nom (ex. Plats, Boissons, Desserts)', minLength: 1),
        ],
        onSubmit: () async {
          final ref = _categories.doc();
          await ref.set({
            'id': ref.id,
            'name': name.text.trim(),
            'position': position,
            'active': true,
            'companyId': session.companyId,
            'restaurantId': restaurantRef.id,
            'createdAt': FieldValue.serverTimestamp(),
            'createdBy': uid,
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedBy': uid,
          });
          return {'id': ref.id};
        },
      ),
    );
    if (created != null) onSelect(created['id'] as String);
  }
}

class _ProductsPanel extends StatelessWidget {
  const _ProductsPanel({
    super.key,
    required this.restaurant,
    required this.categoryId,
    required this.session,
  });

  final Doc restaurant;
  final String categoryId;
  final Session session;

  @override
  Widget build(BuildContext context) {
    final currency = '${restaurant.data()?['currency'] ?? ''}';
    // Pas de orderBy ici : le tri se fait côté application, ce qui évite
    // de créer un index composite pour chaque requête.
    final products = restaurant.reference
        .collection('products')
        .where('categoryId', isEqualTo: categoryId)
        .snapshots();

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showProductDialog(
          context,
          restaurant: restaurant,
          categoryId: categoryId,
          session: session,
        ),
        icon: const Icon(Icons.add),
        label: const Text('Nouveau produit'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: products,
        builder: (context, s) {
          if (s.hasError) return Center(child: Text('Erreur : ${s.error}'));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final docs = [...s.data!.docs]..sort((a, b) =>
              '${a.data()['name']}'.compareTo('${b.data()['name']}'));
          if (docs.isEmpty) {
            return const Center(child: Text('Aucun produit dans cette catégorie.'));
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [for (final p in docs) _productTile(context, p, currency)],
          );
        },
      ),
    );
  }

  Widget _productTile(
      BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> p, String currency) {
    final d = p.data();
    final inactive = d['status'] == 'inactive';
    final price = (d['price'] as num?)?.toInt() ?? 0;
    final promo = (d['promoPrice'] as num?)?.toInt();
    final allergens = (d['allergens'] as List? ?? const [])
        .map((a) => allergenLabels[a] ?? '$a')
        .join(', ');
    final groups = (d['optionGroups'] as List? ?? const []).length;

    return Opacity(
      opacity: inactive ? 0.5 : 1,
      child: Card(
        child: ListTile(
          title: Text('${d['name']}${inactive ? ' (inactif)' : ''}'),
          subtitle: Text([
            promo != null
                ? '${formatMoney(promo, currency)} au lieu de ${formatMoney(price, currency)}'
                : formatMoney(price, currency),
            if (d['station'] != null) stationLabels[d['station']] ?? '${d['station']}',
            if (groups > 0) '$groups groupe(s) d\'options',
            if (allergens.isNotEmpty) 'Allergènes : $allergens',
          ].join(' · ')),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: d['available'] == true ? 'Disponible' : 'Suspendu',
                child: Switch(
                  value: d['available'] == true,
                  onChanged: inactive
                      ? null
                      : (v) => p.reference.update({
                            'available': v,
                            'updatedAt': FieldValue.serverTimestamp(),
                            'updatedBy': session.user.uid,
                          }),
                ),
              ),
              IconButton(
                tooltip: 'Modifier',
                icon: const Icon(Icons.edit),
                onPressed: () => showProductDialog(
                  context,
                  restaurant: restaurant,
                  categoryId: categoryId,
                  session: session,
                  existing: p,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
