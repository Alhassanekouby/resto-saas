import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import 'password_pages.dart';

/// Écran cuisine (KDS) — K1 et K2.
class KitchenTab extends StatelessWidget {
  const KitchenTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: session,
      company: company,
      builder: (context, restaurants) => restaurants.isEmpty
          ? Center(child: Text(tr('Aucun établissement accessible.')))
          : _KitchenBoard(session: session, restaurants: restaurants),
    );
  }
}

class _KitchenBoard extends StatefulWidget {
  const _KitchenBoard({required this.session, required this.restaurants});
  final Session session;
  final List<RestaurantDoc> restaurants;

  @override
  State<_KitchenBoard> createState() => _KitchenBoardState();
}

class _KitchenBoardState extends State<_KitchenBoard> {
  String? _restaurantId;
  String? _station; // null = tous les postes
  late Stream<QuerySnapshot<Map<String, dynamic>>> _tasks;
  Timer? _ticker;
  final Set<String> _busy = {};

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  @override
  void initState() {
    super.initState();
    _subscribe();
    // Rafraîchit l'affichage des temps d'attente toutes les 30 secondes.
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _subscribe() {
    // Deux filtres d'égalité au maximum : aucun index composite nécessaire.
    Query<Map<String, dynamic>> q = _restaurant.reference
        .collection('kitchen_tasks')
        .where('open', isEqualTo: true);
    if (_station != null) q = q.where('station', isEqualTo: _station);
    _tasks = q.snapshots();
  }

  Future<void> _act(QueryDocumentSnapshot<Map<String, dynamic>> task, String action) async {
    setState(() => _busy.add(task.id));
    try {
      await Api.instance.updateKitchenTask(
        companyId: widget.session.companyId!,
        restaurantId: _restaurant.id,
        taskId: task.id,
        action: action,
      );
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(task.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (widget.restaurants.length > 1)
                SizedBox(
                  width: 240,
                  child: DropdownButtonFormField<String>(
                    initialValue: _restaurant.id,
                    decoration: InputDecoration(labelText: tr('Établissement')),
                    items: [
                      for (final r in widget.restaurants)
                        DropdownMenuItem(value: r.id, child: Text('${r.data()?['name']}')),
                    ],
                    onChanged: (id) => setState(() {
                      _restaurantId = id;
                      _subscribe();
                    }),
                  ),
                ),
              ChoiceChip(
                label: Text(tr('Tous les postes')),
                selected: _station == null,
                onSelected: (_) => setState(() {
                  _station = null;
                  _subscribe();
                }),
              ),
              for (final e in stationLabels.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _station == e.key,
                  onSelected: (_) => setState(() {
                    _station = e.key;
                    _subscribe();
                  }),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _tasks,
            builder: (context, s) {
              if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              // Les plus anciennes d'abord (tri côté application).
              final tasks = [...s.data!.docs]..sort((a, b) {
                  final ta = a.data()['createdAt'] as Timestamp?;
                  final tb = b.data()['createdAt'] as Timestamp?;
                  return (ta?.millisecondsSinceEpoch ?? 0).compareTo(tb?.millisecondsSinceEpoch ?? 0);
                });
              if (tasks.isEmpty) {
                return Center(child: Text(tr('Aucune commande en attente. 👨‍🍳')));
              }
              return GridView.extent(
                maxCrossAxisExtent: 360,
                childAspectRatio: 0.8,
                padding: const EdgeInsets.all(12),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                children: [for (final t in tasks) _ticket(context, t)],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _ticket(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> t) {
    final d = t.data();
    final theme = Theme.of(context);
    final created = (d['createdAt'] as Timestamp?)?.toDate();
    final minutes = created == null ? 0 : DateTime.now().difference(created).inMinutes;
    final status = '${d['status']}';
    final busy = _busy.contains(t.id);

    // Code couleur de l'attente : vert < 10 min, orange < 20 min, rouge au-delà.
    final Color edge = minutes >= 20
        ? theme.colorScheme.error
        : minutes >= 10
            ? Colors.orange
            : theme.colorScheme.primary;

    final where = d['tableLabel'] != null
        ? tr('Table {0}', [d['tableLabel']])
        : (d['orderType'] == 'takeaway' ? tr('À emporter') : tr('Sur place'));
    final items = (d['items'] as List? ?? const []).whereType<Map>().toList();

    return Card(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: edge, width: 3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(tr('n° {0}', [d['displayNumber']]), style: theme.textTheme.headlineSmall),
                const Spacer(),
                Text(tr('{0} min', [minutes]), style: theme.textTheme.titleMedium?.copyWith(color: edge)),
              ],
            ),
            Text('$where · ${stationLabels[d['station']] ?? d['station']}' '${d['customerName'] != null ? ' · ${d['customerName']}' : ''}'),
            if (d['orderNote'] != null)
              Text(tr('Note : {0}', [d['orderNote']]), style: const TextStyle(fontStyle: FontStyle.italic)),
            const Divider(),
            Expanded(
              child: ListView(
                children: [
                  for (final i in items) ...[
                    Text('${i['quantity']} × ${i['name']}', style: theme.textTheme.titleMedium),
                    for (final o in (i['options'] as List? ?? const [])) Text('   • $o'),
                    if (i['note'] != null)
                      Text('   « ${i['note']} »', style: const TextStyle(fontStyle: FontStyle.italic)),
                    // Scénario 9 : allergènes mis en évidence.
                    if ((i['allergens'] as List? ?? const []).isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4, bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        color: theme.colorScheme.errorContainer,
                        child: Text(
                          tr('⚠ Allergènes : {0}', [(i['allergens'] as List).map((a) => allergenLabels[a] ?? a).join(', ')]),
                          style: TextStyle(
                              color: theme.colorScheme.onErrorContainer, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (status == 'pending')
              OutlinedButton(
                onPressed: busy ? null : () => _act(t, 'start'),
                child: Text(tr('Commencer')),
              ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: busy ? null : () => _act(t, 'done'),
              child: Text(status == 'in_progress' ? tr('En cours · Marquer prêt') : tr('Prêt')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Écran du cuisinier : uniquement la cuisine.
class KitchenPage extends StatelessWidget {
  const KitchenPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final company = FirebaseFirestore.instance.collection('companies').doc(session.companyId);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Cuisine')),
        actions: [
          const LanguageButton(),
          Center(child: Text('${loginLabel(session.user.email)} · ${roleLabels[session.role] ?? ''}')),
          const ChangePasswordButton(),
          IconButton(
            tooltip: tr('Se déconnecter'),
            icon: const Icon(Icons.logout),
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: KitchenTab(session: session, company: company),
    );
  }
}
