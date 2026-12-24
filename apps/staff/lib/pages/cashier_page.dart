import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/firebase_config.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import '../widgets/form_dialog.dart';
import 'receipt_page.dart';

/// Libellés des moyens de paiement.
const Map<String, String> paymentMethodLabels = {
  'cash': 'Espèces',
  'orange_money': 'Orange Money',
  'mtn_momo': 'MTN MoMo',
};

/// Libellés du statut de paiement (indépendant du statut de préparation).
const Map<String, String> paymentStatusLabels = {
  'unpaid': 'À payer',
  'partially_paid': 'Payée en partie',
  'paid': 'Payée',
  'partially_refunded': 'Remboursée en partie',
  'refunded': 'Remboursée',
};

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Sprint 6 — Caisse : ouverture, encaissements, remboursements, clôture.
class CashierTab extends StatelessWidget {
  const CashierTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: session,
      company: company,
      builder: (context, restaurants) => restaurants.isEmpty
          ? const Center(child: Text('Aucun établissement accessible.'))
          : _Cashier(session: session, restaurants: restaurants),
    );
  }
}

class _Cashier extends StatefulWidget {
  const _Cashier({required this.session, required this.restaurants});
  final Session session;
  final List<RestaurantDoc> restaurants;

  @override
  State<_Cashier> createState() => _CashierState();
}

class _CashierState extends State<_Cashier> {
  String? _restaurantId;
  String? _streamsFor;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _state;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _orders;

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  Map<String, dynamic> get _ids => {
        'companyId': widget.session.companyId,
        'restaurantId': _restaurant.id,
      };

  void _ensureStreams() {
    final r = _restaurant;
    if (_streamsFor == r.id) return;
    _streamsFor = r.id;
    _state = r.reference.collection('cash_state').doc('main').snapshots();
    _orders = r.reference
        .collection('orders')
        .orderBy('createdAt', descending: true)
        .limit(60)
        .snapshots();
  }

  String get _currency => (_restaurant.data()?['currency'] as String?) ?? '';

  Future<void> _openSession() async {
    final float = TextEditingController(text: '0');
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Ouvrir la caisse',
        submitLabel: 'Ouvrir',
        fieldsBuilder: (_) => [
          TextFormField(
            controller: float,
            decoration: InputDecoration(labelText: 'Fond de caisse compté ($_currency)'),
            keyboardType: TextInputType.number,
            validator: (v) => parseMoney(v ?? '') == null ? 'Montant invalide' : null,
          ),
        ],
        onSubmit: () => Api.instance.openCashSession({
          ..._ids,
          'openingFloat': parseMoney(float.text),
        }),
      ),
    );
  }

  Future<void> _closeSession(String sessionId) async {
    final counted = TextEditingController();
    final note = TextEditingController();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Clôturer la caisse',
        submitLabel: 'Clôturer définitivement',
        fieldsBuilder: (_) => [
          const Text('Comptez les espèces présentes dans le tiroir. '
              'Une caisse clôturée ne peut plus être modifiée.'),
          const SizedBox(height: 12),
          TextFormField(
            controller: counted,
            decoration: InputDecoration(labelText: 'Espèces comptées ($_currency)'),
            keyboardType: TextInputType.number,
            validator: (v) => parseMoney(v ?? '') == null ? 'Montant invalide' : null,
          ),
          TextFormField(
            controller: note,
            decoration: const InputDecoration(labelText: 'Commentaire (facultatif)'),
            maxLength: 300,
          ),
        ],
        onSubmit: () => Api.instance.closeCashSession({
          ..._ids,
          'sessionId': sessionId,
          'countedCash': parseMoney(counted.text),
          if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
        }),
      ),
    );
    if (result == null || !mounted) return;
    final report = Map<String, dynamic>.from(result['report'] as Map);
    await showDialog<void>(
      context: context,
      builder: (_) => _ReportDialog(report: report, currency: _currency),
    );
  }

  @override
  Widget build(BuildContext context) {
    _ensureStreams();
    return Column(
      children: [
        if (widget.restaurants.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DropdownButtonFormField<String>(
              initialValue: _restaurant.id,
              decoration: const InputDecoration(labelText: 'Établissement'),
              items: [
                for (final r in widget.restaurants)
                  DropdownMenuItem(value: r.id, child: Text('${r.data()?['name'] ?? r.id}')),
              ],
              onChanged: (v) => setState(() => _restaurantId = v),
            ),
          ),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _state,
          builder: (context, s) {
            if (s.hasError) return ListTile(title: Text('Erreur : ${s.error}'));
            final sessionId = s.data?.data()?['openSessionId'] as String?;
            final theme = Theme.of(context);
            return Card(
              margin: const EdgeInsets.all(16),
              color: sessionId == null
                  ? theme.colorScheme.errorContainer
                  : theme.colorScheme.primaryContainer,
              child: ListTile(
                leading: Icon(sessionId == null ? Icons.lock : Icons.point_of_sale),
                title: Text(sessionId == null ? 'Caisse fermée' : 'Caisse ouverte'),
                subtitle: Text(sessionId == null
                    ? 'Ouvrez la caisse pour encaisser.'
                    : 'Session $sessionId'),
                trailing: sessionId == null
                    ? FilledButton.icon(
                        onPressed: _openSession,
                        icon: const Icon(Icons.lock_open),
                        label: const Text('Ouvrir la caisse'),
                      )
                    : OutlinedButton.icon(
                        onPressed: () => _closeSession(sessionId),
                        icon: const Icon(Icons.lock),
                        label: const Text('Clôturer'),
                      ),
              ),
            );
          },
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _orders,
            builder: (context, s) {
              if (s.hasError) return Center(child: Text('Erreur : ${s.error}'));
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final toPay = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final done = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              for (final d in s.data!.docs) {
                final data = d.data();
                final paid = data['paymentStatus'] == 'paid' ||
                    data['paymentStatus'] == 'refunded' ||
                    data['paymentStatus'] == 'partially_refunded';
                if (data['status'] == 'cancelled' || paid) {
                  done.add(d);
                } else {
                  toPay.add(d);
                }
              }
              return ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  _header(context, 'À encaisser (${toPay.length})'),
                  if (toPay.isEmpty)
                    const ListTile(title: Text('Aucune commande à encaisser.')),
                  for (final d in toPay) _orderTile(d),
                  _header(context, 'Payées ou annulées'),
                  for (final d in done) _orderTile(d),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(text, style: Theme.of(context).textTheme.titleMedium),
      );

  Widget _orderTile(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final o = d.data();
    final currency = (o['currency'] as String?) ?? _currency;
    final total = _int(o['total']);
    final net = _int(o['paidAmount']) - _int(o['refundedAmount']);
    final cancelled = o['status'] == 'cancelled';
    final where = o['orderType'] == 'takeaway'
        ? 'À emporter'
        : (o['tableLabel'] != null ? 'Table ${o['tableLabel']}' : 'Sur place');
    return ListTile(
      leading: CircleAvatar(child: Text('${o['displayNumber'] ?? ''}')),
      title: Text('${formatMoney(total, currency)} · $where'),
      subtitle: Text([
        orderStatusLabels[o['status']] ?? '${o['status']}',
        cancelled ? 'Annulée' : (paymentStatusLabels[o['paymentStatus']] ?? 'À payer'),
        if (!cancelled && net > 0 && net < total) 'reste ${formatMoney(total - net, currency)}',
      ].join(' · ')),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => OrderPaymentPage(
          session: widget.session,
          restaurant: _restaurant,
          orderRef: d.reference,
        ),
      )),
    );
  }
}

/// Rapport de clôture (scénario 21).
class _ReportDialog extends StatelessWidget {
  const _ReportDialog({required this.report, required this.currency});
  final Map<String, dynamic> report;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final totals = Map<String, dynamic>.from((report['totalsByMethod'] as Map?) ?? const {});
    final diff = _int(report['difference']);
    String m(Object? v) => formatMoney(_int(v), currency);
    return AlertDialog(
      title: const Text('Caisse clôturée'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row('Fond de caisse', m(report['openingFloat'])),
            for (final e in totals.entries)
              _row(paymentMethodLabels[e.key] ?? e.key, m(e.value)),
            const Divider(),
            _row('Espèces encaissées', m(report['cashIn'])),
            _row('Espèces remboursées', m(report['cashOut'])),
            _row('Espèces attendues', m(report['expectedCash'])),
            _row('Espèces comptées', m(report['countedCash'])),
            const Divider(),
            _row(
              diff == 0 ? 'Écart' : (diff < 0 ? 'Écart (manque)' : 'Écart (excédent)'),
              m(diff),
              color: diff == 0 ? null : Colors.red,
            ),
            const SizedBox(height: 8),
            Text('${_int(report['paymentsCount'])} paiement(s), '
                '${_int(report['refundsCount'])} remboursement(s).'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Fermer')),
      ],
    );
  }

  Widget _row(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(label)),
          Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

/// Détail d'une commande côté caisse : paiements, remboursements, annulation, ticket.
class OrderPaymentPage extends StatefulWidget {
  const OrderPaymentPage({
    super.key,
    required this.session,
    required this.restaurant,
    required this.orderRef,
  });
  final Session session;
  final RestaurantDoc restaurant;
  final DocumentReference<Map<String, dynamic>> orderRef;

  @override
  State<OrderPaymentPage> createState() => _OrderPaymentPageState();
}

class _OrderPaymentPageState extends State<OrderPaymentPage> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _order =
      widget.orderRef.snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _payments = widget
      .restaurant.reference
      .collection('payments')
      .where('orderId', isEqualTo: widget.orderRef.id)
      .snapshots();

  Map<String, dynamic> get _ids => {
        'companyId': widget.session.companyId,
        'restaurantId': widget.restaurant.id,
      };

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<Map<String, dynamic>> Function() call, String ok) async {
    try {
      await call();
      _toast(ok);
    } on ApiException catch (e) {
      _toast(e.toString());
    }
  }

  Future<void> _cash(int remaining, String currency) async {
    final amount = TextEditingController(text: '$remaining');
    final tendered = TextEditingController();
    final key = newIdempotencyKey();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Paiement en espèces',
        submitLabel: 'Encaisser',
        fieldsBuilder: (_) => [
          Text('Reste à payer : ${formatMoney(remaining, currency)}'),
          const SizedBox(height: 8),
          TextFormField(
            controller: amount,
            decoration: InputDecoration(
                labelText: 'Montant encaissé ($currency)',
                helperText: 'Moins que le reste = paiement en plusieurs fois'),
            keyboardType: TextInputType.number,
            validator: (v) {
              final n = parseMoney(v ?? '');
              if (n == null || n <= 0) return 'Montant invalide';
              if (n > remaining) return 'Supérieur au reste à payer';
              return null;
            },
          ),
          TextFormField(
            controller: tendered,
            decoration: InputDecoration(
                labelText: 'Somme remise par le client ($currency, facultatif)'),
            keyboardType: TextInputType.number,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return null;
              final t = parseMoney(v);
              final n = parseMoney(amount.text) ?? 0;
              if (t == null || t < n) return 'Inférieure au montant encaissé';
              return null;
            },
          ),
        ],
        onSubmit: () => Api.instance.recordCashPayment({
          ..._ids,
          'orderId': widget.orderRef.id,
          'amount': parseMoney(amount.text),
          if (tendered.text.trim().isNotEmpty) 'tendered': parseMoney(tendered.text),
          'idempotencyKey': key,
        }),
      ),
    );
    if (result == null) return;
    final change = _int(result['change']);
    _toast(change > 0
        ? 'Encaissé. Monnaie à rendre : ${formatMoney(change, currency)}'
        : 'Paiement encaissé.');
  }

  Future<void> _mobile(int remaining, String currency) async {
    final amount = TextEditingController(text: '$remaining');
    final phone = TextEditingController(text: '+224 ');
    var method = 'orange_money';
    final key = newIdempotencyKey();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Paiement mobile money',
        submitLabel: 'Envoyer la demande',
        fieldsBuilder: (_) => [
          DropdownButtonFormField<String>(
            initialValue: method,
            decoration: const InputDecoration(labelText: 'Opérateur'),
            items: const [
              DropdownMenuItem(value: 'orange_money', child: Text('Orange Money')),
              DropdownMenuItem(value: 'mtn_momo', child: Text('MTN MoMo')),
            ],
            onChanged: (v) => method = v ?? method,
          ),
          TextFormField(
            controller: phone,
            decoration: const InputDecoration(labelText: 'Téléphone du client'),
            keyboardType: TextInputType.phone,
            validator: (v) => RegExp(r'^\+?\d{8,15}$')
                    .hasMatch((v ?? '').replaceAll(RegExp(r'[\s.-]'), ''))
                ? null
                : 'Numéro invalide',
          ),
          TextFormField(
            controller: amount,
            decoration: InputDecoration(labelText: 'Montant ($currency)'),
            keyboardType: TextInputType.number,
            validator: (v) {
              final n = parseMoney(v ?? '');
              if (n == null || n <= 0) return 'Montant invalide';
              if (n > remaining) return 'Supérieur au reste à payer';
              return null;
            },
          ),
        ],
        onSubmit: () => Api.instance.initiateMobilePayment({
          ..._ids,
          'orderId': widget.orderRef.id,
          'amount': parseMoney(amount.text),
          'method': method,
          'phone': phone.text,
          'idempotencyKey': key,
        }),
      ),
    );
    if (result == null) return;
    _toast((result['instructions'] as String?) ?? 'Demande envoyée, en attente du client.');
  }

  Future<void> _refund(String paymentId, int refundable, String currency) async {
    final amount = TextEditingController(text: '$refundable');
    final reason = TextEditingController();
    final key = newIdempotencyKey();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Rembourser',
        submitLabel: 'Rembourser',
        fieldsBuilder: (_) => [
          TextFormField(
            controller: amount,
            decoration: InputDecoration(
                labelText: 'Montant ($currency)',
                helperText: 'Maximum ${formatMoney(refundable, currency)}'),
            keyboardType: TextInputType.number,
            validator: (v) {
              final n = parseMoney(v ?? '');
              if (n == null || n <= 0) return 'Montant invalide';
              if (n > refundable) return 'Supérieur au montant remboursable';
              return null;
            },
          ),
          TextFormField(
            controller: reason,
            decoration: const InputDecoration(labelText: 'Motif (obligatoire)'),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().length < 3 ? 'Motif obligatoire' : null,
          ),
        ],
        onSubmit: () => Api.instance.refundPayment({
          ..._ids,
          'paymentId': paymentId,
          'amount': parseMoney(amount.text),
          'reason': reason.text.trim(),
          'idempotencyKey': key,
        }),
      ),
    ).then((r) {
      if (r != null) _toast('Remboursement enregistré.');
    });
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: 'Annuler la commande',
        submitLabel: 'Annuler la commande',
        fieldsBuilder: (_) => [
          const Text('La commande reste dans l\'historique. '
              'Les tickets cuisine et l\'écran public sont mis à jour.'),
          TextFormField(
            controller: reason,
            decoration: const InputDecoration(labelText: 'Motif (obligatoire)'),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().length < 3 ? 'Motif obligatoire' : null,
          ),
        ],
        onSubmit: () => Api.instance.cancelOrder({
          ..._ids,
          'orderId': widget.orderRef.id,
          'reason': reason.text.trim(),
        }),
      ),
    ).then((r) {
      if (r != null) _toast('Commande annulée.');
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _order,
      builder: (context, s) {
        final o = s.data?.data();
        if (o == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
                child: s.hasError ? Text('Erreur : ${s.error}') : const CircularProgressIndicator()),
          );
        }
        final currency = (o['currency'] as String?) ?? '';
        final total = _int(o['total']);
        final paid = _int(o['paidAmount']);
        final refunded = _int(o['refundedAmount']);
        final cancelled = o['status'] == 'cancelled';
        final lines = (o['lines'] as List?) ?? const [];
        final receiptNumber = o['receiptNumber'] as String?;
        String m(int v) => formatMoney(v, currency);

        return Scaffold(
          appBar: AppBar(
            title: Text('Commande n° ${o['displayNumber']}'),
            actions: [
              if (receiptNumber != null)
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => ReceiptPage(
                      receiptRef: widget.restaurant.reference
                          .collection('receipts')
                          .doc(widget.orderRef.id),
                    ),
                  )),
                  icon: const Icon(Icons.receipt_long),
                  label: Text('Ticket $receiptNumber'),
                ),
            ],
          ),
          body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _payments,
            builder: (context, ps) {
              final payments = <QueryDocumentSnapshot<Map<String, dynamic>>>[
                ...?ps.data?.docs,
              ];
              final pendingSum = payments
                  .where((p) => p.data()['status'] == 'pending')
                  .fold<int>(0, (acc, p) => acc + _int(p.data()['amount']));
              final remaining = total - (paid - refunded) - pendingSum;
              final canPay = !cancelled && remaining > 0;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final l in lines)
                            Text('${(l as Map)['quantity']} × ${l['name']}   '
                                '${m(_int(l['lineTotal']))}'),
                          const Divider(),
                          Text('Total TTC : ${m(total)}  (dont TVA ${m(_int(o['vatTotal']))})',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text('Encaissé : ${m(paid)}'
                              '${refunded > 0 ? ' · Remboursé : ${m(refunded)}' : ''}'),
                          if (pendingSum > 0) Text('En attente mobile money : ${m(pendingSum)}'),
                          Text(
                            cancelled
                                ? 'Commande annulée : ${o['cancelReason'] ?? ''}'
                                : 'Reste à payer : ${m(remaining < 0 ? 0 : remaining)}',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: cancelled ? Colors.red : null),
                          ),
                          Text('Préparation : ${orderStatusLabels[o['status']] ?? o['status']}'
                              ' · Paiement : ${paymentStatusLabels[o['paymentStatus']] ?? 'À payer'}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    FilledButton.icon(
                      onPressed: canPay ? () => _cash(remaining, currency) : null,
                      icon: const Icon(Icons.payments),
                      label: const Text('Espèces'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: canPay ? () => _mobile(remaining, currency) : null,
                      icon: const Icon(Icons.phone_android),
                      label: const Text('Mobile money'),
                    ),
                    if (!cancelled && paid - refunded == 0 && o['status'] != 'served')
                      OutlinedButton.icon(
                        onPressed: _cancel,
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Annuler la commande'),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Text('Paiements', style: Theme.of(context).textTheme.titleMedium),
                  if (payments.isEmpty) const ListTile(title: Text('Aucun paiement.')),
                  for (final p in payments) _paymentTile(p, currency),
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _paymentTile(QueryDocumentSnapshot<Map<String, dynamic>> p, String currency) {
    final d = p.data();
    final status = d['status'] as String?;
    final amount = _int(d['amount']);
    final refunded = _int(d['refundedAmount']);
    final label = paymentMethodLabels[d['method']] ?? '${d['method']}';
    final statusText = switch (status) {
      'pending' => 'en attente du client',
      'failed' => 'échoué',
      'succeeded' => refunded > 0 ? 'remboursé ${formatMoney(refunded, currency)}' : 'encaissé',
      _ => '$status',
    };
    return ListTile(
      leading: Icon(status == 'pending'
          ? Icons.hourglass_top
          : (status == 'failed' ? Icons.error_outline : Icons.check_circle)),
      title: Text('$label · ${formatMoney(amount, currency)}'),
      subtitle: Text([
        statusText,
        if (_int(d['change']) > 0) 'monnaie rendue ${formatMoney(_int(d['change']), currency)}',
        if (d['phoneMasked'] != null) '${d['phoneMasked']}',
      ].join(' · ')),
      trailing: Wrap(spacing: 4, children: [
        // Émulateur seulement : on joue le rôle de l'opérateur.
        if (status == 'pending' && FirebaseConfig.useEmulators) ...[
          TextButton(
            onPressed: () => _run(
                () => Api.instance.simulateMobilePayment(
                    {..._ids, 'paymentId': p.id, 'outcome': 'succeeded'}),
                'Paiement confirmé par l\'opérateur (simulation).'),
            child: const Text('Simuler : validé'),
          ),
          TextButton(
            onPressed: () => _run(
                () => Api.instance.simulateMobilePayment(
                    {..._ids, 'paymentId': p.id, 'outcome': 'failed'}),
                'Paiement refusé (simulation).'),
            child: const Text('Simuler : refusé'),
          ),
        ],
        if (status == 'succeeded' && widget.session.canRefund && amount - refunded > 0)
          TextButton(
            onPressed: () => _refund(p.id, amount - refunded, currency),
            child: const Text('Rembourser'),
          ),
        IconButton(
          tooltip: 'Copier la référence',
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () => Clipboard.setData(ClipboardData(text: p.id)),
        ),
      ]),
    );
  }
}
