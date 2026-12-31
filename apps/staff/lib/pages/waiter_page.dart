import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/offline_queue.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import '../widgets/offline_banner.dart';
import 'cashier_page.dart';
import 'floor_page.dart';
import 'orders_page.dart';
import 'password_pages.dart';

/// C4 — Prise de commande par le serveur, avec le même moteur que le client.
class WaiterTab extends StatefulWidget {
  const WaiterTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  State<WaiterTab> createState() => _WaiterTabState();
}

class _WaiterTabState extends State<WaiterTab> {
  String? _restaurantId;
  String _orderType = 'dine_in';
  final _table = TextEditingController();
  String? _confirmedTable;
  StreamSubscription<String>? _queueMessages;

  @override
  void initState() {
    super.initState();
    // Commandes hors ligne envoyées (ou refusées) au retour de la connexion.
    _queueMessages = LocalOrderQueue.instance.messages.listen((m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    });
  }

  @override
  void dispose() {
    _queueMessages?.cancel();
    _table.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: widget.session,
      company: widget.company,
      builder: (context, restaurants) {
        if (restaurants.isEmpty) {
          return Center(child: Text(tr('Aucun établissement accessible.')));
        }
        var restaurant = restaurants.first;
        for (final r in restaurants) {
          if (r.id == _restaurantId) restaurant = r;
        }
        final ready = _orderType == 'takeaway' || _confirmedTable != null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const OfflineBanner(),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (restaurants.length > 1)
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<String>(
                        initialValue: restaurant.id,
                        decoration: InputDecoration(labelText: tr('Établissement')),
                        items: [
                          for (final r in restaurants)
                            DropdownMenuItem(
                                value: r.id, child: Text('${r.data()?['name']}')),
                        ],
                        onChanged: (id) => setState(() => _restaurantId = id),
                      ),
                    ),
                  SegmentedButton<String>(
                    segments: [
                      ButtonSegment(value: 'dine_in', label: Text(tr('Sur place'))),
                      ButtonSegment(value: 'takeaway', label: Text(tr('À emporter'))),
                    ],
                    selected: {_orderType},
                    onSelectionChanged: (s) => setState(() {
                      _orderType = s.first;
                      _confirmedTable = null;
                    }),
                  ),
                  if (_orderType == 'dine_in')
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: _table,
                        decoration: InputDecoration(labelText: tr('N° de table')),
                        onSubmitted: (_) => _confirmTable(),
                      ),
                    ),
                  if (_orderType == 'dine_in')
                    FilledButton.tonal(
                      onPressed: _confirmTable,
                      child: Text(_confirmedTable == null
                          ? tr('Ouvrir la table')
                          : tr('Table {0} ✓', [_confirmedTable])),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: !ready
                  ? Center(child: Text(tr('Saisissez le numéro de table.')))
                  : OrderingView(
                      key: ValueKey('${restaurant.id}/$_orderType/$_confirmedTable'),
                      restaurantRef: restaurant.reference,
                      channel: 'waiter',
                      orderType: _orderType,
                      tableLabel: _orderType == 'dine_in' ? _confirmedTable : null,
                      askCustomerName: _orderType == 'takeaway',
                      offlineQueue: LocalOrderQueue.instance,
                      onQueued: (order) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('Pas de connexion : commande gardée ({0}). Elle partira en cuisine dès le retour du réseau.', [order.label])),
                        ));
                        setState(() {
                          _confirmedTable = null;
                          _table.clear();
                        });
                      },
                      onOrderPlaced: (result) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(tr('Commande n° {0} envoyée en cuisine.', [result.displayNumber])),
                        ));
                        setState(() {
                          _confirmedTable = null;
                          _table.clear();
                        });
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  void _confirmTable() {
    final value = _table.text.trim();
    if (!RegExp(r'^[A-Za-z0-9 -]{1,12}$').hasMatch(value)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Numéro de table invalide (12 caractères maximum).'))),
      );
      return;
    }
    setState(() => _confirmedTable = value);
  }
}

/// Écran du serveur et du caissier : uniquement la prise de commande.
class WaiterPage extends StatelessWidget {
  const WaiterPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) {
    final company =
        FirebaseFirestore.instance.collection('companies').doc(session.companyId);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Prise de commande')),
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
      body: DefaultTabController(
        length: session.canCash ? 4 : 3,
        child: Column(
          children: [
            TabBar(tabs: [
              Tab(icon: const Icon(Icons.room_service), text: tr('Prise de commande')),
              Tab(icon: const Icon(Icons.table_restaurant), text: tr('Salle')),
              Tab(icon: const Icon(Icons.receipt_long), text: tr('Commandes')),
              if (session.canCash)
                Tab(icon: const Icon(Icons.point_of_sale), text: tr('Caisse')),
            ]),
            Expanded(
              child: TabBarView(children: [
                WaiterTab(session: session, company: company),
                FloorTab(session: session, company: company),
                OrdersTab(session: session, company: company),
                if (session.canCash) CashierTab(session: session, company: company),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}
