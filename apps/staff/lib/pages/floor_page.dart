import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import '../widgets/form_dialog.dart';
import 'qr_sheet_page.dart';

/// T1 — Plan de salle et commandes prêtes à servir.
class FloorTab extends StatelessWidget {
  const FloorTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: session,
      company: company,
      builder: (context, restaurants) => restaurants.isEmpty
          ? Center(child: Text(tr('Aucun établissement accessible.')))
          : _Floor(session: session, restaurants: restaurants),
    );
  }
}

Map<String, String> get tableStatusLabels => {
  'free': tr('Libre'),
  'occupied': tr('Occupée'),
  'cleaning': tr('À nettoyer'),
};

final RegExp tableLabelPattern = RegExp(r'^[A-Za-z0-9 -]{1,12}$');

class _Floor extends StatefulWidget {
  const _Floor({required this.session, required this.restaurants});
  final Session session;
  final List<RestaurantDoc> restaurants;

  @override
  State<_Floor> createState() => _FloorState();
}

class _FloorState extends State<_Floor> {
  String? _restaurantId;

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  bool get _canEdit => widget.session.canEditCatalog;

  Color _statusColor(BuildContext context, String status) => switch (status) {
        'occupied' => Theme.of(context).colorScheme.primary,
        'cleaning' => Colors.orange,
        _ => Theme.of(context).colorScheme.outline,
      };

  Future<void> _setStatus(DocumentReference<Map<String, dynamic>> ref, String status) {
    return ref.update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': widget.session.user.uid,
    });
  }

  Future<void> _editTable({QueryDocumentSnapshot<Map<String, dynamic>>? existing}) async {
    final d = existing?.data() ?? const <String, dynamic>{};
    final label = TextEditingController(text: d['label'] as String?);
    final zone = TextEditingController(text: d['zone'] as String?);
    final seats = TextEditingController(text: d['seats'] != null ? '${d['seats']}' : '');
    final uid = widget.session.user.uid;
    final tables = _restaurant.reference.collection('tables');

    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: existing == null ? tr('Nouvelle table') : tr('Modifier la table'),
        submitLabel: tr('Enregistrer'),
        fieldsBuilder: (_) => [
          TextFormField(
            controller: label,
            decoration: InputDecoration(
                labelText: tr('Numéro ou nom de table'), hintText: tr('ex. 12, T3, Terrasse 2')),
            validator: (v) => tableLabelPattern.hasMatch(v?.trim() ?? '')
                ? null
                : tr('Lettres, chiffres, espaces et tirets ; 12 caractères maximum'),
          ),
          requiredField(zone, tr('Zone (facultatif, ex. Terrasse)'), optional: true),
          TextFormField(
            controller: seats,
            decoration: InputDecoration(labelText: tr('Places (facultatif)')),
            keyboardType: TextInputType.number,
            validator: (v) => (v == null || v.isEmpty || (int.tryParse(v) ?? 0) > 0)
                ? null
                : tr('Nombre entier positif'),
          ),
        ],
        onSubmit: () async {
          final labelValue = label.text.trim();
          // Deux tables ne peuvent pas porter le même numéro (QR code).
          final same = await tables.where('label', isEqualTo: labelValue).get();
          if (same.docs.any((t) => t.id != existing?.id)) {
            throw ApiException(tr('La table « {0} » existe déjà.', [labelValue]));
          }
          final data = <String, dynamic>{
            'label': labelValue,
            'zone': zone.text.trim().isEmpty ? null : zone.text.trim(),
            'seats': seats.text.trim().isEmpty ? null : int.parse(seats.text.trim()),
            'companyId': widget.session.companyId,
            'restaurantId': _restaurant.id,
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedBy': uid,
          };
          if (existing != null) {
            await existing.reference.update(data);
            return {'id': existing.id};
          }
          final ref = tables.doc();
          await ref.set({
            ...data,
            'id': ref.id,
            'status': 'free',
            'createdAt': FieldValue.serverTimestamp(),
            'createdBy': uid,
          });
          return {'id': ref.id};
        },
      ),
    );
  }

  Future<void> _served(QueryDocumentSnapshot<Map<String, dynamic>> order) async {
    try {
      await Api.instance.markOrderServed(
        companyId: widget.session.companyId!,
        restaurantId: _restaurant.id,
        orderId: order.id,
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = _restaurant;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.restaurants.length > 1)
                SizedBox(
                  width: 260,
                  child: DropdownButtonFormField<String>(
                    initialValue: restaurant.id,
                    decoration: InputDecoration(labelText: tr('Établissement')),
                    items: [
                      for (final r in widget.restaurants)
                        DropdownMenuItem(value: r.id, child: Text('${r.data()?['name']}')),
                    ],
                    onChanged: (id) => setState(() => _restaurantId = id),
                  ),
                ),
              if (_canEdit)
                FilledButton.tonalIcon(
                  onPressed: () => _editTable(),
                  icon: const Icon(Icons.add),
                  label: Text(tr('Table')),
                ),
              if (_canEdit)
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => QrSheetPage(
                      companyId: widget.session.companyId!,
                      restaurant: restaurant,
                    ),
                  )),
                  icon: const Icon(Icons.qr_code_2),
                  label: Text(tr('QR codes à imprimer')),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ----- Plan de salle -----
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: ValueKey('tables-${restaurant.id}'),
                  stream: restaurant.reference.collection('tables').snapshots(),
                  builder: (context, s) {
                    if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
                    if (!s.hasData) return const Center(child: CircularProgressIndicator());
                    final tables = [...s.data!.docs]..sort((a, b) =>
                        '${a.data()['zone'] ?? ''}${a.data()['label']}'
                            .compareTo('${b.data()['zone'] ?? ''}${b.data()['label']}'));
                    if (tables.isEmpty) {
                      return Center(
                        child: Text(_canEdit
                            ? tr('Aucune table. Ajoutez-en avec le bouton « Table ».')
                            : tr('Aucune table configurée.')),
                      );
                    }
                    final byZone = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
                    for (final t in tables) {
                      byZone.putIfAbsent('${t.data()['zone'] ?? tr('Salle')}', () => []).add(t);
                    }
                    return ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        for (final zone in byZone.entries) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(zone.key, style: theme.textTheme.titleMedium),
                          ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [for (final t in zone.value) _tableCard(context, t)],
                          ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const VerticalDivider(width: 1),
              // ----- Commandes prêtes à servir -----
              SizedBox(
                width: 320,
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  key: ValueKey('ready-${restaurant.id}'),
                  stream: restaurant.reference
                      .collection('orders')
                      .where('status', isEqualTo: 'ready')
                      .snapshots(),
                  builder: (context, s) {
                    if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
                    if (!s.hasData) return const Center(child: CircularProgressIndicator());
                    final orders = s.data!.docs;
                    return ListView(
                      padding: const EdgeInsets.all(12),
                      children: [
                        Text(tr('Prêtes à servir ({0})', [orders.length]),
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 8),
                        if (orders.isEmpty) Text(tr('Aucune commande prête.')),
                        for (final o in orders)
                          Card(
                            child: ListTile(
                              title: Text(tr('n° {0}', [o.data()['displayNumber']])),
                              subtitle: Text(o.data()['tableLabel'] != null
                                  ? tr('Table {0}', [o.data()['tableLabel']])
                                  : (o.data()['customerName'] ?? tr('À emporter')).toString()),
                              trailing: FilledButton(
                                onPressed: () => _served(o),
                                child: Text(tr('Remise')),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tableCard(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> t) {
    final d = t.data();
    final status = '${d['status']}';
    final color = _statusColor(context, status);
    return SizedBox(
      width: 150,
      height: 120,
      child: Card(
        shape: RoundedRectangleBorder(
          side: BorderSide(color: color, width: 3),
          borderRadius: BorderRadius.circular(12),
        ),
        child: PopupMenuButton<String>(
          tooltip: tr('Changer le statut'),
          onSelected: (value) {
            if (value == 'edit') {
              _editTable(existing: t);
            } else {
              _setStatus(t.reference, value);
            }
          },
          itemBuilder: (_) => [
            for (final e in tableStatusLabels.entries)
              PopupMenuItem(value: e.key, child: Text(e.value)),
            if (_canEdit) const PopupMenuDivider(),
            if (_canEdit) PopupMenuItem(value: 'edit', child: Text(tr('Modifier…'))),
          ],
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${d['label']}', style: Theme.of(context).textTheme.headlineSmall),
                if (d['seats'] != null) Text(tr('{0} places', [d['seats']])),
                const SizedBox(height: 4),
                Text(tableStatusLabels[status] ?? status,
                    style: TextStyle(color: color, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
