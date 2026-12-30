import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import '../widgets/form_dialog.dart';
import 'bill_page.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;

/// $4 / scénario 19 — Commandes en cours, avec annulation pour le serveur
/// tant que la commande n'est pas partie en cuisine.
class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: session,
      company: company,
      builder: (context, restaurants) => restaurants.isEmpty
          ? Center(child: Text(tr('Aucun établissement accessible.')))
          : _Orders(session: session, restaurants: restaurants),
    );
  }
}

class _Orders extends StatefulWidget {
  const _Orders({required this.session, required this.restaurants});
  final Session session;
  final List<RestaurantDoc> restaurants;

  @override
  State<_Orders> createState() => _OrdersState();
}

class _OrdersState extends State<_Orders> {
  String? _restaurantId;
  String? _streamFor;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _orders;

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  /// Même règle que le serveur (canCancelOrder) : l'écran n'affiche le
  /// bouton que si l'annulation sera acceptée.
  bool _canCancel(Map<String, dynamic> o) {
    final status = o['status'];
    if (status == 'served' || status == 'cancelled') return false;
    if (_int(o['paidAmount']) - _int(o['refundedAmount']) > 0) return false;
    if (widget.session.canRefund) return true;
    return status == 'new';
  }

  Future<void> _cancel(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final reason = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Annuler la commande n° {0}', [d.data()['displayNumber']]),
        submitLabel: tr('Annuler la commande'),
        fieldsBuilder: (_) => [
          Text(tr('La commande reste dans l\'historique. La cuisine et l\'écran public sont prévenus.')),
          TextFormField(
            controller: reason,
            decoration: InputDecoration(labelText: tr('Motif (obligatoire)')),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().length < 3 ? tr('Motif obligatoire') : null,
          ),
        ],
        onSubmit: () => Api.instance.cancelOrder({
          'companyId': widget.session.companyId,
          'restaurantId': _restaurant.id,
          'orderId': d.id,
          'reason': reason.text.trim(),
        }),
      ),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Commande annulée.'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _restaurant;
    if (_streamFor != r.id) {
      _streamFor = r.id;
      _orders = r.reference
          .collection('orders')
          .orderBy('createdAt', descending: true)
          .limit(60)
          .snapshots();
    }
    return Column(
      children: [
        if (widget.restaurants.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DropdownButtonFormField<String>(
              initialValue: r.id,
              decoration: InputDecoration(labelText: tr('Établissement')),
              items: [
                for (final x in widget.restaurants)
                  DropdownMenuItem(value: x.id, child: Text('${x.data()?['name'] ?? x.id}')),
              ],
              onChanged: (v) => setState(() => _restaurantId = v),
            ),
          ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _orders,
            builder: (context, s) {
              if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final active = <QueryDocumentSnapshot<Map<String, dynamic>>>[
                for (final d in s.data!.docs)
                  if (d.data()['status'] != 'served' && d.data()['status'] != 'cancelled') d,
              ];
              if (active.isEmpty) {
                return Center(child: Text(tr('Aucune commande en cours.')));
              }
              return ListView(
                children: [
                  for (final d in active) _tile(d),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _tile(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final o = d.data();
    final where = o['orderType'] == 'takeaway'
        ? tr('À emporter{0}', [o['customerName'] != null ? ' · ${o['customerName']}' : ''])
        : tr('Table {0}', [o['tableLabel'] ?? '-']);
    final canCancel = _canCancel(o);
    return ListTile(
      leading: CircleAvatar(child: Text('${o['displayNumber'] ?? ''}')),
      // Montant à payer par le client : frais de service plateforme inclus.
      title: Text('$where · ${formatMoney(_int(o['total']) + _int(o['platformFee']), '${o['currency'] ?? ''}')}'),
      subtitle: Text(orderStatusLabels[o['status']] ?? '${o['status']}'),
      trailing: Wrap(spacing: 8, children: [
        // Tchat avec le client qui a passé la commande.
        if (o['customerUid'] != null)
          OrderChatButton(
            orderRef: d.reference,
            order: o,
            side: 'staff',
            title: tr('Commande n° {0} · {1}', [o['displayNumber'], o['customerName'] ?? tr('Client')]),
          ),
        // Addition à présenter au client (avec suggestions de pourboire).
        if (o['paymentStatus'] != 'paid')
          OutlinedButton.icon(
            onPressed: () => _bill(d),
            icon: const Icon(Icons.request_quote_outlined),
            label: Text(tr('Addition')),
          ),
        if (canCancel)
          OutlinedButton.icon(
            onPressed: () => _cancel(d),
            icon: const Icon(Icons.cancel_outlined),
            label: Text(tr('Annuler')),
          ),
      ]),
    );
  }

  Future<void> _bill(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final restaurantRef = d.reference.parent.parent!;
      final bill = await Api.instance.issueBill(
        companyId: restaurantRef.parent.parent!.id,
        restaurantId: restaurantRef.id,
        orderId: d.id,
      );
      await navigator.push(MaterialPageRoute<void>(builder: (_) => BillPage(bill: bill)));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}
