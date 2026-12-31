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
import '../widgets/tip_field.dart';
import 'bill_page.dart';

/// Libellés des moyens de paiement.
Map<String, String> get paymentMethodLabels => {
  for (final id in const [
    'cash', 'orange_money', 'mtn_momo', 'moov_money', 'wave', 'free_money', 'airtel_money', 'tmoney', 'afrimoney', 'card',
  ])
    id: paymentMethodLabel(id),
};

/// Libellés du statut de paiement (indépendant du statut de préparation).
Map<String, String> get paymentStatusLabels => {
  'unpaid': tr('À payer'),
  'partially_paid': tr('Payée en partie'),
  'paid': tr('Payée'),
  'partially_refunded': tr('Remboursée en partie'),
  'refunded': tr('Remboursée'),
};

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Colonnes de la caisse.
enum CashierColumn { toPay, paid, refunded, other }

/// Range une commande dans sa colonne : remboursée (même en partie), annulée
/// ou autre, payée, ou encore à payer.
CashierColumn cashierColumnOf(Map<String, dynamic> o) {
  final pay = o['paymentStatus'];
  if (pay == 'refunded' || pay == 'partially_refunded') return CashierColumn.refunded;
  if (o['status'] == 'cancelled') return CashierColumn.other;
  if (pay == 'paid') return CashierColumn.paid;
  if (pay == null || pay == 'unpaid' || pay == 'partially_paid') return CashierColumn.toPay;
  return CashierColumn.other;
}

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
          ? Center(child: Text(tr('Aucun établissement accessible.')))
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
        title: tr('Ouvrir la caisse'),
        submitLabel: tr('Ouvrir'),
        fieldsBuilder: (_) => [
          TextFormField(
            controller: float,
            decoration: InputDecoration(labelText: tr('Fond de caisse compté ({0})', [_currency])),
            keyboardType: TextInputType.number,
            validator: (v) => parseMoney(v ?? '') == null ? tr('Montant invalide') : null,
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
        title: tr('Clôturer la caisse'),
        submitLabel: tr('Clôturer définitivement'),
        fieldsBuilder: (_) => [
          Text(tr('Comptez les espèces présentes dans le tiroir. Une caisse clôturée ne peut plus être modifiée.')),
          const SizedBox(height: 12),
          TextFormField(
            controller: counted,
            decoration: InputDecoration(labelText: tr('Espèces comptées ({0})', [_currency])),
            keyboardType: TextInputType.number,
            validator: (v) => parseMoney(v ?? '') == null ? tr('Montant invalide') : null,
          ),
          TextFormField(
            controller: note,
            decoration: InputDecoration(labelText: tr('Commentaire (facultatif)')),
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
              decoration: InputDecoration(labelText: tr('Établissement')),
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
            if (s.hasError) return ListTile(title: Text(tr('Erreur : {0}', [s.error])));
            final sessionId = s.data?.data()?['openSessionId'] as String?;
            final theme = Theme.of(context);
            return Card(
              margin: const EdgeInsets.all(16),
              color: sessionId == null
                  ? theme.colorScheme.errorContainer
                  : theme.colorScheme.primaryContainer,
              child: ListTile(
                leading: Icon(sessionId == null ? Icons.lock : Icons.point_of_sale),
                title: Text(sessionId == null ? tr('Caisse fermée') : tr('Caisse ouverte')),
                subtitle: Text(sessionId == null
                    ? tr('Ouvrez la caisse pour encaisser.')
                    : tr('Session {0}', [sessionId])),
                trailing: sessionId == null
                    ? FilledButton.icon(
                        onPressed: _openSession,
                        icon: const Icon(Icons.lock_open),
                        label: Text(tr('Ouvrir la caisse')),
                      )
                    : OutlinedButton.icon(
                        onPressed: () => _closeSession(sessionId),
                        icon: const Icon(Icons.lock),
                        label: Text(tr('Clôturer')),
                      ),
              ),
            );
          },
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _orders,
            builder: (context, s) {
              if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
              if (!s.hasData) return const Center(child: CircularProgressIndicator());
              final toPay = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final paid = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final refunded = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              final others = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
              for (final d in s.data!.docs) {
                switch (cashierColumnOf(d.data())) {
                  case CashierColumn.toPay:
                    toPay.add(d);
                  case CashierColumn.paid:
                    paid.add(d);
                  case CashierColumn.refunded:
                    refunded.add(d);
                  case CashierColumn.other:
                    others.add(d);
                }
              }
              final columns = [
                _column(tr('À payer ({0})', [toPay.length]), Icons.payments_outlined, RestoColors.blue,
                    toPay, tr('Aucune commande à encaisser.')),
                _column(tr('Payées ({0})', [paid.length]), Icons.check_circle_outline, RestoColors.green,
                    paid, tr('Aucune commande payée.')),
                _column(tr('Remboursées ({0})', [refunded.length]), Icons.undo, RestoColors.red,
                    refunded, tr('Aucune commande remboursée.')),
                _column(tr('Autres ({0})', [others.length]), Icons.more_horiz, RestoColors.black,
                    others, tr('Aucune autre commande.')),
              ];
              return LayoutBuilder(builder: (context, box) {
                // Écran large : les 4 colonnes côte à côte ; sinon on fait
                // défiler les colonnes de gauche à droite.
                if (box.maxWidth >= 1100) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final c in columns)
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: c)),
                      ],
                    ),
                  );
                }
                return ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (final c in columns)
                      SizedBox(
                        width: box.maxWidth < 420 ? box.maxWidth - 40 : 340,
                        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: c),
                      ),
                  ],
                );
              });
            },
          ),
        ),
      ],
    );
  }

  /// Une colonne de la caisse : encadré épais jaune + couleur du statut.
  Widget _column(
    String title,
    IconData icon,
    Color color,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> orders,
    String empty,
  ) {
    return DoubleFrame(
      inner: color,
      title: title,
      icon: icon,
      expand: true,
      child: orders.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(empty, style: const TextStyle(color: RestoColors.ink)),
            )
          : ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 4),
              itemCount: orders.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) => _orderTile(orders[i]),
            ),
    );
  }

  Widget _orderTile(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final o = d.data();
    final currency = (o['currency'] as String?) ?? _currency;
    final total = _int(o['total']);
    final net = _int(o['paidAmount']) - _int(o['refundedAmount']);
    final cancelled = o['status'] == 'cancelled';
    final where = o['orderType'] == 'takeaway'
        ? tr('À emporter')
        : (o['tableLabel'] != null ? tr('Table {0}', [o['tableLabel']]) : tr('Sur place'));
    return ListTile(
      leading: CircleAvatar(child: Text('${o['displayNumber'] ?? ''}')),
      title: Text('${formatMoney(total, currency)} · $where'),
      subtitle: Text([
        orderStatusLabels[o['status']] ?? '${o['status']}',
        cancelled ? tr('Annulée') : (paymentStatusLabels[o['paymentStatus']] ?? tr('À payer')),
        if (!cancelled && net > 0 && net < total) tr('reste {0}', [formatMoney(total - net, currency)]),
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
      title: Text(tr('Caisse clôturée')),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _row(tr('Fond de caisse'), m(report['openingFloat'])),
            for (final e in totals.entries)
              _row(paymentMethodLabels[e.key] ?? e.key, m(e.value)),
            const Divider(),
            _row(tr('Espèces encaissées'), m(report['cashIn'])),
            _row(tr('Espèces remboursées'), m(report['cashOut'])),
            _row(tr('Espèces attendues'), m(report['expectedCash'])),
            _row(tr('Espèces comptées'), m(report['countedCash'])),
            const Divider(),
            _row(
              diff == 0 ? tr('Écart') : (diff < 0 ? tr('Écart (manque)') : tr('Écart (excédent)')),
              m(diff),
              color: diff == 0 ? null : Colors.red,
            ),
            const SizedBox(height: 8),
            Text(tr('{0} paiement(s), {1} remboursement(s).', [_int(report['paymentsCount']), _int(report['refundsCount'])])),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Fermer'))),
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

  /// Moyens électroniques du pays de l'établissement (et leur activation).
  late final Future<Map<String, dynamic>> _options = Api.instance.paymentOptions(_ids);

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

  List<num>? get _tipPercents => TipField.percentsOf(widget.restaurant.data());

  int _tipOf(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Future<void> _bill() async {
    try {
      final bill = await Api.instance.issueBill(
        companyId: widget.restaurant.reference.parent.parent!.id,
        restaurantId: widget.restaurant.id,
        orderId: widget.orderRef.id,
      );
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => BillPage(bill: bill)));
    } on ApiException catch (e) {
      _toast(e.toString());
    }
  }

  /// Frais de service plateforme encore à percevoir (avec le paiement qui solde).
  int _feeDue(Map<String, dynamic> o, List<QueryDocumentSnapshot<Map<String, dynamic>>> payments) {
    final pending = payments
        .where((p) => p.data()['status'] == 'pending')
        .fold<int>(0, (s, p) => s + _int(p.data()['fee']));
    final due = _int(o['platformFee']) - _int(o['platformFeePaid']) - pending;
    return due < 0 ? 0 : due;
  }

  /// Le montant saisi par la caisse INCLUT les frais de service plateforme
  /// (collectés par le restaurant). Part de la commande envoyée au serveur :
  /// le reste à payer si le paiement solde tout, sinon le montant saisi (acompte).
  int _orderPart(TextEditingController amount, int remaining, int feeDue) {
    final n = parseMoney(amount.text) ?? 0;
    return n >= remaining + feeDue ? remaining : n;
  }

  /// Vérifie un montant saisi (frais de service inclus).
  String? _checkAmount(String? v, int remaining, int feeDue, String currency) {
    final n = parseMoney(v ?? '');
    if (n == null || n <= 0) return tr('Montant invalide');
    if (n > remaining + feeDue) return tr('Supérieur au reste à payer');
    if (feeDue > 0 && n > remaining && n < remaining + feeDue) {
      return tr('Pour solder, encaissez {0} (frais de service inclus)', [formatMoney(remaining + feeDue, currency)]);
    }
    return null;
  }

  Future<void> _cash(int remaining, String currency, int feeDue) async {
    final amount = TextEditingController(text: '${remaining + feeDue}');
    final tendered = TextEditingController();
    final tip = TextEditingController();
    final percents = _tipPercents;
    final key = newIdempotencyKey();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Paiement en espèces'),
        submitLabel: tr('Encaisser'),
        fieldsBuilder: (_) => [
          Text(tr('Reste à payer : {0}', [formatMoney(remaining + feeDue, currency)])),
          if (feeDue > 0)
            Text(tr('dont frais de service plateforme : {0}', [formatMoney(feeDue, currency)])),
          const SizedBox(height: 8),
          TextFormField(
            controller: amount,
            decoration: InputDecoration(
                labelText: tr('Montant encaissé ({0})', [currency]),
                helperText: tr('Moins que le reste = paiement en plusieurs fois')),
            keyboardType: TextInputType.number,
            validator: (v) => _checkAmount(v, remaining, feeDue, currency),
          ),
          TextFormField(
            controller: tendered,
            decoration: InputDecoration(
                labelText: tr('Somme remise par le client ({0}, facultatif)', [currency])),
            keyboardType: TextInputType.number,
            validator: (v) {
              if (v == null || v.trim().isEmpty) return null;
              final t = parseMoney(v);
              final n = (parseMoney(amount.text) ?? 0) + _tipOf(tip);
              if (t == null || t < n) return tr('Inférieure au montant encaissé');
              return null;
            },
          ),
          if (percents != null)
            TipField(
              controller: tip,
              baseAmount: () => _orderPart(amount, remaining, feeDue),
              currency: currency,
              percents: percents,
            ),
        ],
        onSubmit: () => Api.instance.recordCashPayment({
          ..._ids,
          'orderId': widget.orderRef.id,
          'amount': _orderPart(amount, remaining, feeDue),
          if (tendered.text.trim().isNotEmpty) 'tendered': parseMoney(tendered.text),
          if (_tipOf(tip) > 0) 'tip': _tipOf(tip),
          'idempotencyKey': key,
        }),
      ),
    );
    if (result == null) return;
    final change = _int(result['change']);
    _toast(change > 0
        ? tr('Encaissé. Monnaie à rendre : {0}', [formatMoney(change, currency)])
        : tr('Paiement encaissé.'));
  }

  /// Paiement électronique : mobile money (téléphone du client) ou carte
  /// bancaire (page sécurisée du prestataire, jamais de numéro de carte ici).
  Future<void> _electronic(int remaining, String currency, int feeDue, {required bool card}) async {
    List<Map<String, dynamic>> methods;
    try {
      final options = await _options;
      methods = [
        for (final m in (options['methods'] as List? ?? const []))
          if ((m as Map)['kind'] == (card ? 'card' : 'mobile')) Map<String, dynamic>.from(m),
      ];
    } on ApiException catch (e) {
      _toast(e.toString());
      return;
    }
    final active = methods.where((m) => m['active'] == true).toList();
    if (active.isEmpty) {
      _toast(methods.isEmpty
          ? (card
              ? tr('Le paiement par carte n\'est pas proposé dans ce pays.')
              : tr('Aucun mobile money n\'est proposé dans ce pays.'))
          : tr('Ce moyen de paiement n\'est pas encore activé. Encaissez en espèces.'));
      return;
    }
    if (!mounted) return;
    final amount = TextEditingController(text: '${remaining + feeDue}');
    final prefix = countryOfRestaurant(widget.restaurant.data())?.phonePrefix ?? '+';
    final phone = TextEditingController(text: '$prefix ');
    final tip = TextEditingController();
    final percents = _tipPercents;
    var method = '${active.first['id']}';
    final key = newIdempotencyKey();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: card ? tr('Paiement par carte bancaire') : tr('Paiement mobile money'),
        submitLabel: card ? tr('Créer le lien de paiement') : tr('Envoyer la demande'),
        fieldsBuilder: (_) => [
          if (!card) ...[
            DropdownButtonFormField<String>(
              initialValue: method,
              decoration: InputDecoration(labelText: tr('Opérateur')),
              items: [
                for (final m in methods)
                  DropdownMenuItem(
                    value: '${m['id']}',
                    enabled: m['active'] == true,
                    child: Text(m['active'] == true
                        ? paymentMethodLabel('${m['id']}')
                        : tr('{0} (bientôt disponible)', [paymentMethodLabel('${m['id']}')])),
                  ),
              ],
              onChanged: (v) => method = v ?? method,
            ),
            TextFormField(
              controller: phone,
              decoration: InputDecoration(labelText: tr('Téléphone du client')),
              keyboardType: TextInputType.phone,
              validator: (v) => RegExp(r'^\+?\d{8,15}$')
                      .hasMatch((v ?? '').replaceAll(RegExp(r'[\s.-]'), ''))
                  ? null
                  : tr('Numéro invalide'),
            ),
          ] else
            Text(tr('Le client saisit sa carte sur la page sécurisée du prestataire (lien ou QR code sur son téléphone). Aucun numéro de carte n\'est enregistré.')),
          Text(tr('Reste à payer : {0}', [formatMoney(remaining + feeDue, currency)])),
          if (feeDue > 0)
            Text(tr('dont frais de service plateforme : {0}', [formatMoney(feeDue, currency)])),
          TextFormField(
            controller: amount,
            decoration: InputDecoration(labelText: tr('Montant ({0})', [currency])),
            keyboardType: TextInputType.number,
            validator: (v) => _checkAmount(v, remaining, feeDue, currency),
          ),
          if (percents != null)
            TipField(
              controller: tip,
              baseAmount: () => _orderPart(amount, remaining, feeDue),
              currency: currency,
              percents: percents,
            ),
        ],
        onSubmit: () => Api.instance.initiateMobilePayment({
          ..._ids,
          'orderId': widget.orderRef.id,
          'amount': _orderPart(amount, remaining, feeDue),
          if (_tipOf(tip) > 0) 'tip': _tipOf(tip),
          'method': card ? 'card' : method,
          if (!card) 'phone': phone.text,
          'idempotencyKey': key,
        }),
      ),
    );
    if (result == null) return;
    final url = result['checkoutUrl'] as String?;
    if (url != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(tr('Lien de paiement sécurisé')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Ouvrez ce lien sur le téléphone du client ou sur ce poste. Le paiement sera confirmé automatiquement.')),
            const SizedBox(height: 8),
            SelectableText(url),
          ]),
          actions: [
            TextButton.icon(
              onPressed: () => Clipboard.setData(ClipboardData(text: url)),
              icon: const Icon(Icons.copy),
              label: Text(tr('Copier le lien')),
            ),
            if (openExternalUrl != null)
              TextButton.icon(
                onPressed: () => openExternalUrl!(url),
                icon: const Icon(Icons.open_in_new),
                label: Text(tr('Ouvrir')),
              ),
            FilledButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Fermer'))),
          ],
        ),
      );
      return;
    }
    _toast((result['instructions'] as String?) ?? tr('Demande envoyée, en attente du client.'));
  }

  Future<void> _refund(String paymentId, int refundable, String currency) async {
    final amount = TextEditingController(text: '$refundable');
    final reason = TextEditingController();
    final key = newIdempotencyKey();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Rembourser'),
        submitLabel: tr('Rembourser'),
        fieldsBuilder: (_) => [
          TextFormField(
            controller: amount,
            decoration: InputDecoration(
                labelText: tr('Montant ({0})', [currency]),
                helperText: tr('Maximum {0}', [formatMoney(refundable, currency)])),
            keyboardType: TextInputType.number,
            validator: (v) {
              final n = parseMoney(v ?? '');
              if (n == null || n <= 0) return tr('Montant invalide');
              if (n > refundable) return tr('Supérieur au montant remboursable');
              return null;
            },
          ),
          TextFormField(
            controller: reason,
            decoration: InputDecoration(labelText: tr('Motif (obligatoire)')),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().length < 3 ? tr('Motif obligatoire') : null,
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
      if (r != null) _toast(tr('Remboursement enregistré.'));
    });
  }

  Future<void> _cancel() async {
    final reason = TextEditingController();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Annuler la commande'),
        submitLabel: tr('Annuler la commande'),
        fieldsBuilder: (_) => [
          Text(tr('La commande reste dans l\'historique. Les tickets cuisine et l\'écran public sont mis à jour.')),
          TextFormField(
            controller: reason,
            decoration: InputDecoration(labelText: tr('Motif (obligatoire)')),
            maxLength: 200,
            validator: (v) => (v ?? '').trim().length < 3 ? tr('Motif obligatoire') : null,
          ),
        ],
        onSubmit: () => Api.instance.cancelOrder({
          ..._ids,
          'orderId': widget.orderRef.id,
          'reason': reason.text.trim(),
        }),
      ),
    ).then((r) {
      if (r != null) _toast(tr('Commande annulée.'));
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
                child: s.hasError ? Text(tr('Erreur : {0}', [s.error])) : const CircularProgressIndicator()),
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
            title: Text(tr('Commande n° {0}', [o['displayNumber']])),
            actions: [
              if (o['customerUid'] != null)
                OrderChatButton(
                  orderRef: widget.orderRef,
                  order: o,
                  side: 'staff',
                  title: tr('Commande n° {0} · {1}', [o['displayNumber'], o['customerName'] ?? tr('Client')]),
                ),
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
                  label: Text(tr('Ticket {0}', [receiptNumber])),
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
                            Text('${(l as Map)['quantity']} × ${l['name']}   ' '${m(_int(l['lineTotal']))}'),
                          const Divider(),
                          if (o['discount'] is Map)
                            Text(tr('Réduction (code {0}) : -{1}', [
                              (o['discount'] as Map)['code'],
                              m(_int((o['discount'] as Map)['amount'])),
                            ])),
                          Text(tr('Total TTC : {0}  (dont TVA {1})', [m(total), m(_int(o['vatTotal']))]),
                              style: Theme.of(context).textTheme.titleMedium),
                          Text(tr('Encaissé : {0}{1}', [m(paid), refunded > 0 ? tr(' · Remboursé : {0}', [m(refunded)]) : ''])),
                          if (pendingSum > 0) Text(tr('En attente mobile money : {0}', [m(pendingSum)])),
                          if (_int(o['tipTotal']) > 0) Text(tr('Pourboires : {0}', [m(_int(o['tipTotal']))])),
                          if (_int(o['platformFee']) > 0)
                            Text(tr('Frais de service plateforme : {0} (collectés par le restaurant, à reverser à l\'éditeur){1}', [
                              m(_int(o['platformFee'])),
                              _int(o['platformFeePaid']) >= _int(o['platformFee']) ? tr(' · perçus') : '',
                            ])),
                          if (_int(o['platformFee']) > 0)
                            Text(tr('Montant total à payer par le client : {0}', [m(total + _int(o['platformFee']))]),
                                style: Theme.of(context).textTheme.titleMedium),
                          Text(
                            cancelled
                                ? tr('Commande annulée : {0}', [o['cancelReason'] ?? ''])
                                : tr('Reste à payer : {0}', [m((remaining < 0 ? 0 : remaining) + _feeDue(o, payments))]),
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: cancelled ? Colors.red : null),
                          ),
                          Text(tr('Préparation : {0} · Paiement : {1}', [orderStatusLabels[o['status']] ?? o['status'], paymentStatusLabels[o['paymentStatus']] ?? tr('À payer')])),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 12, runSpacing: 12, children: [
                    FilledButton.icon(
                      onPressed: canPay ? () => _cash(remaining, currency, _feeDue(o, payments)) : null,
                      icon: const Icon(Icons.payments),
                      label: Text(tr('Espèces')),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: canPay ? () => _electronic(remaining, currency, _feeDue(o, payments), card: false) : null,
                      icon: const Icon(Icons.phone_android),
                      label: Text(tr('Mobile money')),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: canPay ? () => _electronic(remaining, currency, _feeDue(o, payments), card: true) : null,
                      icon: const Icon(Icons.credit_card),
                      label: Text(tr('Carte bancaire')),
                    ),
                    if (!cancelled)
                      OutlinedButton.icon(
                        onPressed: _bill,
                        icon: const Icon(Icons.request_quote_outlined),
                        label: Text(tr('Émettre l\'addition')),
                      ),
                    if (!cancelled && paid - refunded == 0 && o['status'] != 'served')
                      OutlinedButton.icon(
                        onPressed: _cancel,
                        icon: const Icon(Icons.cancel_outlined),
                        label: Text(tr('Annuler la commande')),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Text(tr('Paiements'), style: Theme.of(context).textTheme.titleMedium),
                  if (payments.isEmpty) ListTile(title: Text(tr('Aucun paiement.'))),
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
      'pending' => tr('en attente du client'),
      'failed' => tr('échoué'),
      'succeeded' => refunded > 0 ? tr('remboursé {0}', [formatMoney(refunded, currency)]) : tr('encaissé'),
      _ => '$status',
    };
    return ListTile(
      leading: Icon(status == 'pending'
          ? Icons.hourglass_top
          : (status == 'failed' ? Icons.error_outline : Icons.check_circle)),
      title: Text('$label · ${formatMoney(amount, currency)}'),
      subtitle: Text([
        statusText,
        if (_int(d['tip']) > 0) tr('pourboire {0}', [formatMoney(_int(d['tip']), currency)]),
        if (_int(d['fee']) > 0) tr('frais plateforme {0}', [formatMoney(_int(d['fee']), currency)]),
        if (_int(d['change']) > 0) tr('monnaie rendue {0}', [formatMoney(_int(d['change']), currency)]),
        if (d['phoneMasked'] != null) '${d['phoneMasked']}',
        if (d['channel'] == 'online') tr('payé en ligne par le client'),
      ].join(' · ')),
      trailing: Wrap(spacing: 4, children: [
        // Compte marchand du restaurant : statut réel demandé à l'opérateur.
        if (status == 'pending' && d['directAccount'] == true)
          TextButton.icon(
            onPressed: () => _run(
                () => Api.instance.checkPaymentStatus({..._ids, 'paymentId': p.id}),
                tr('Statut vérifié auprès de l\'opérateur.')),
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(tr('Vérifier le paiement')),
          ),
        // Émulateur seulement : on joue le rôle de l'opérateur.
        if (status == 'pending' && FirebaseConfig.useEmulators && d['directAccount'] != true) ...[
          TextButton(
            onPressed: () => _run(
                () => Api.instance.simulateMobilePayment(
                    {..._ids, 'paymentId': p.id, 'outcome': 'succeeded'}),
                tr('Paiement confirmé par l\'opérateur (simulation).')),
            child: Text(tr('Simuler : validé')),
          ),
          TextButton(
            onPressed: () => _run(
                () => Api.instance.simulateMobilePayment(
                    {..._ids, 'paymentId': p.id, 'outcome': 'failed'}),
                tr('Paiement refusé (simulation).')),
            child: Text(tr('Simuler : refusé')),
          ),
        ],
        if (status == 'succeeded' && widget.session.canRefund && amount - refunded > 0)
          TextButton(
            onPressed: () => _refund(p.id, amount - refunded, currency),
            child: Text(tr('Rembourser')),
          ),
        IconButton(
          tooltip: tr('Copier la référence'),
          icon: const Icon(Icons.copy, size: 18),
          onPressed: () => Clipboard.setData(ClipboardData(text: p.id)),
        ),
      ]),
    );
  }
}
