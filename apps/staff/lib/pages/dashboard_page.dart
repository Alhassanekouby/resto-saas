import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/platform_actions.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import 'cashier_page.dart' show paymentMethodLabels;

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Date courte (jj/mm/aaaa, heure locale).
String _day(DateTime t) {
  final l = t.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}/${two(l.month)}/${l.year}';
}

/// Totaux d'une période, additionnés à partir des documents du jour.
class PeriodStats {
  int revenue = 0;
  int ordersCount = 0;
  int paidOrders = 0;
  int paidOrdersTotal = 0;
  int vatCollected = 0;
  int refundsTotal = 0;
  // Pourboires : hors chiffre d'affaires.
  int tipsTotal = 0;
  // Commissions de la plateforme perçues : dues à l'éditeur, hors CA.
  int platformFeesTotal = 0;
  int cancelledCount = 0;
  final Map<String, int> byMethod = {};
  final Map<String, int> byChannel = {};
  final Map<String, ({String name, int quantity, int amount})> products = {};
  final Map<String, int> revenueByDay = {};

  int get averageBasket => paidOrders == 0 ? 0 : (paidOrdersTotal / paidOrders).round();

  void add(Map<String, dynamic> d) {
    revenue += _int(d['revenue']);
    ordersCount += _int(d['ordersCount']);
    paidOrders += _int(d['paidOrders']);
    paidOrdersTotal += _int(d['paidOrdersTotal']);
    vatCollected += _int(d['vatCollected']);
    refundsTotal += _int(d['refundsTotal']);
    tipsTotal += _int(d['tipsTotal']);
    platformFeesTotal += _int(d['platformFeesTotal']);
    cancelledCount += _int(d['cancelledCount']);
    revenueByDay['${d['date']}'] = _int(d['revenue']);
    void sumMap(Map<String, int> into, Object? from) {
      if (from is! Map) return;
      from.forEach((k, v) => into['$k'] = (into['$k'] ?? 0) + _int(v));
    }

    sumMap(byMethod, d['byMethod']);
    sumMap(byChannel, d['byChannel']);
    final p = d['products'];
    if (p is Map) {
      p.forEach((id, v) {
        if (v is! Map) return;
        final prev = products['$id'];
        products['$id'] = (
          name: '${v['name'] ?? id}',
          quantity: (prev?.quantity ?? 0) + _int(v['quantity']),
          amount: (prev?.amount ?? 0) + _int(v['amount']),
        );
      });
    }
  }
}

Map<String, String> get channelLabels => {
  'qr': tr('QR code'),
  'waiter': tr('Serveur'),
  'kiosk': tr('Borne'),
};

/// R1 — Tableau de bord du chiffre d'affaires (responsables uniquement).
class DashboardTab extends StatelessWidget {
  const DashboardTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: session,
      company: company,
      builder: (context, restaurants) => restaurants.isEmpty
          ? Center(child: Text(tr('Aucun établissement accessible.')))
          : _Dashboard(restaurants: restaurants),
    );
  }
}

class _Dashboard extends StatefulWidget {
  const _Dashboard({required this.restaurants});
  final List<RestaurantDoc> restaurants;

  @override
  State<_Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<_Dashboard> {
  String? _restaurantId;
  int _days = 1;
  String? _streamsFor;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _stats;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _sessions;
  late Stream<DocumentSnapshot<Map<String, dynamic>>> _balance;

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  List<String> get _dayKeys {
    // Jours à l'heure locale du pays (UTC+1 au Nigeria, UTC-1 au Cap-Vert…).
    final country = countryOfRestaurant(_restaurant.data());
    final now = DateTime.now().toUtc();
    return [
      for (var i = _days - 1; i >= 0; i--)
        businessDayKey(now.subtract(Duration(days: i)), country),
    ];
  }

  void _ensureStreams() {
    final key = '${_restaurant.id}/$_days';
    if (_streamsFor == key) return;
    _streamsFor = key;
    _stats = _restaurant.reference
        .collection('daily_stats')
        .where('date', isGreaterThanOrEqualTo: _dayKeys.first)
        .snapshots();
    _balance = _restaurant.reference
        .collection('commission_balance')
        .doc('current')
        .snapshots();
    _sessions = _restaurant.reference
        .collection('cash_sessions')
        .orderBy('openedAt', descending: true)
        .limit(10)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    _ensureStreams();
    final currency = '${_restaurant.data()?['currency'] ?? ''}';
    String m(int v) => formatMoney(v, currency);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (widget.restaurants.length > 1)
              SizedBox(
                width: 260,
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
            SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 1, label: Text(tr('Aujourd\'hui'))),
                ButtonSegment(value: 7, label: Text(tr('7 jours'))),
                ButtonSegment(value: 30, label: Text(tr('30 jours'))),
              ],
              selected: {_days},
              onSelectionChanged: (s) => setState(() => _days = s.first),
            ),
            FilledButton.tonalIcon(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => _ExportDialog(
                  restaurant: _restaurant,
                  from: _dayKeys.first,
                  to: _dayKeys.last,
                ),
              ),
              icon: const Icon(Icons.download),
              label: Text(tr('Extraire (Excel, PDF)')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _stats,
          builder: (context, s) {
            if (s.hasError) return Text(tr('Erreur : {0}', [s.error]));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final stats = PeriodStats();
            for (final d in s.data!.docs) {
              stats.add(d.data());
            }
            final products = stats.products.values.toList()
              ..sort((a, b) => b.amount.compareTo(a.amount));
            final maxDay = stats.revenueByDay.values.fold<int>(0, (a, b) => b > a ? b : a);
            final methodTotal = stats.byMethod.values.fold<int>(0, (a, b) => a + (b > 0 ? b : 0));

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(spacing: 12, runSpacing: 12, children: [
                  _Kpi(tr('Chiffre d\'affaires net'), m(stats.revenue), Icons.payments, color: RestoColors.green),
                  _Kpi(tr('Commandes'), '${stats.ordersCount}', Icons.receipt_long, color: RestoColors.blue),
                  _Kpi(tr('Panier moyen'), m(stats.averageBasket), Icons.shopping_basket, color: RestoColors.teal),
                  _Kpi(tr('TVA collectée'), m(stats.vatCollected), Icons.account_balance, color: RestoColors.indigo),
                  _Kpi(tr('Remboursements'), m(stats.refundsTotal), Icons.undo, color: RestoColors.red),
                  _Kpi(tr('Pourboires (hors CA)'), m(stats.tipsTotal), Icons.volunteer_activism, color: RestoColors.purple),
                  _CommissionKpi(key: ValueKey(_restaurant.id), balance: _balance, restaurant: _restaurant, companyId: _restaurant.reference.parent.parent!.id, money: m),
                  _Kpi(tr('Annulations'), '${stats.cancelledCount}', Icons.cancel_outlined, color: RestoColors.black),
                ]),
                if (_days > 1)
                  _block(tr('Chiffre d\'affaires par jour'), Icons.bar_chart, RestoColors.green, [
                  SizedBox(
                    height: 160,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final day in _dayKeys)
                          Expanded(
                            child: Tooltip(
                              message: '$day : ${m(stats.revenueByDay[day] ?? 0)}',
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1),
                                child: FractionallySizedBox(
                                  heightFactor: maxDay == 0
                                      ? 0.02
                                      : ((stats.revenueByDay[day] ?? 0) / maxDay).clamp(0.02, 1.0),
                                  alignment: Alignment.bottomCenter,
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: RestoColors.green,
                                      borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Row(children: [
                    Text(_dayKeys.first, style: Theme.of(context).textTheme.bodySmall),
                    const Spacer(),
                    Text(_dayKeys.last, style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ]),
                _block(tr('Par moyen de paiement'), Icons.payments, RestoColors.blue, [
                if (stats.byMethod.isEmpty) Text(tr('Aucun encaissement sur la période.')),
                for (final e in stats.byMethod.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      SizedBox(width: 140, child: Text(paymentMethodLabels[e.key] ?? e.key)),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: methodTotal == 0 ? 0 : (e.value / methodTotal).clamp(0.0, 1.0),
                          minHeight: 10,
                          color: RestoColors.blue,
                          backgroundColor: RestoColors.backgroundBlue,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      SizedBox(
                          width: 140,
                          child: Text(m(e.value), textAlign: TextAlign.right)),
                    ]),
                  ),
                ]),
                _block(tr('Commandes par canal'), Icons.call_split, RestoColors.purple, [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in stats.byChannel.entries)
                    Chip(label: Text('${channelLabels[e.key] ?? e.key} : ${e.value}')),
                ]),
                ]),
                _block(tr('Produits les plus vendus'), Icons.emoji_events, RestoColors.orange, [
                if (products.isEmpty) Text(tr('Aucune commande soldée sur la période.')),
                for (final p in products.take(10))
                  ListTile(
                    dense: true,
                    title: Text(p.name),
                    subtitle: Text(tr('{0} vendu(s)', [p.quantity])),
                    trailing: Text(m(p.amount)),
                  ),
                ]),
              ],
            );
          },
        ),
        _block(tr('Dernières sessions de caisse'), Icons.point_of_sale, RestoColors.teal, [
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _sessions,
          builder: (context, s) {
            if (s.hasError) return Text(tr('Erreur : {0}', [s.error]));
            if (!s.hasData) return const LinearProgressIndicator();
            if (s.data!.docs.isEmpty) return Text(tr('Aucune session de caisse.'));
            return Column(children: [
              for (final d in s.data!.docs)
                Builder(builder: (context) {
                  final x = d.data();
                  final closed = x['status'] == 'closed';
                  final diff = _int(x['difference']);
                  return ListTile(
                    dense: true,
                    leading: Icon(closed ? Icons.lock : Icons.lock_open),
                    title: Text('${x['businessDate'] ?? ''} · ' '${closed ? tr('clôturée') : 'ouverte'}'),
                    subtitle: closed
                        ? Text(tr('Attendu {0} · compté {1}', [m(_int((x['report'] as Map?)?['expectedCash'])), m(_int(x['countedCash']))]))
                        : Text(tr('Fond de caisse {0}', [m(_int(x['openingFloat']))])),
                    trailing: closed
                        ? Text(
                            diff == 0 ? tr('Sans écart') : tr('Écart {0}', [m(diff)]),
                            style: TextStyle(
                                color: diff == 0 ? null : Colors.red,
                                fontWeight: FontWeight.w600),
                          )
                        : null,
                  );
                }),
            ]);
          },
        ),
        ]),
      ],
    );
  }
}

/// Bloc du tableau de bord : encadré jaune + couleur, avec son titre.
Widget _block(String title, IconData icon, Color color, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 20),
      child: DoubleFrame(
        inner: color,
        title: title,
        icon: icon,
        outerWidth: 4,
        innerWidth: 2.5,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

/// Commissions plateforme à reverser : cumul depuis le dernier versement
/// confirmé (remis à zéro à chaque versement), quelle que soit la période.
/// Commissions plateforme à reverser : cumul depuis le dernier versement
/// confirmé (remis à zéro à chaque versement) et date de ce versement.
class _CommissionKpi extends StatefulWidget {
  const _CommissionKpi({super.key, required this.balance, required this.restaurant, required this.companyId, required this.money});
  final Stream<DocumentSnapshot<Map<String, dynamic>>> balance;
  final RestaurantDoc restaurant;
  final String companyId;
  final String Function(int) money;

  @override
  State<_CommissionKpi> createState() => _CommissionKpiState();
}

class _CommissionKpiState extends State<_CommissionKpi> {
  bool _refreshAsked = false;

  /// Solde absent (commissions antérieures) : calcul demandé une fois.
  void _refresh() {
    if (_refreshAsked) return;
    _refreshAsked = true;
    Api.instance
        .commissionBalance({'companyId': widget.companyId, 'restaurantId': widget.restaurant.id})
        .catchError((Object _) => <String, dynamic>{});
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: widget.balance,
      builder: (context, s) {
        if (s.hasData && !s.data!.exists) WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
        final d = s.data?.data();
        final at = d?['lastRemittedAt'];
        return _Kpi(
          tr('Commissions plateforme à reverser'),
          d == null ? '…' : widget.money(_int(d['due'])),
          Icons.account_balance_wallet,
          color: RestoColors.orange,
          note: at is Timestamp
              ? tr('Dernier versement : {0}', [_day(at.toDate())])
              : tr('Aucun versement effectué pour le moment'),
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, {required this.color, this.note});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? note;

  @override
  Widget build(BuildContext context) =>
      ColorKpi(label: label, value: value, icon: icon, color: color, note: note);
}

/// Extraction du tableau de bord en Excel ou en PDF, sur la période affichée
/// ou une autre période choisie (366 jours au plus).
class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.restaurant, required this.from, required this.to});
  final RestaurantDoc restaurant;
  final String from;
  final String to;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<_ExportDialog> {
  late String _from = widget.from;
  late String _to = widget.to;
  String? _busy; // format en cours
  String? _error;

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
      initialDateRange: DateTimeRange(start: DateTime.parse(_from), end: DateTime.parse(_to)),
    );
    if (range == null) return;
    if (range.end.difference(range.start).inDays > 365) {
      setState(() => _error = tr('Période trop longue (366 jours au maximum).'));
      return;
    }
    setState(() {
      _from = _key(range.start);
      _to = _key(range.end);
      _error = null;
    });
  }

  Future<void> _export(String format) async {
    setState(() {
      _busy = format;
      _error = null;
    });
    try {
      final r = await Api.instance.exportDashboard(
        companyId: widget.restaurant.reference.parent.parent!.id,
        restaurantId: widget.restaurant.id,
        from: _from,
        to: _to,
        format: format,
      );
      if (!mounted) return;
      await saveFile(context, base64Decode('${r['base64']}'), '${r['fileName']}', '${r['mimeType']}');
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } catch (e) {
      setState(() => _error = tr('Erreur inattendue : {0}', [e]));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Extraire le tableau de bord')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.restaurant.data()?['name'] ?? ''}',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(tr('Période : du {0} au {1}', [_from, _to]))),
              TextButton.icon(
                onPressed: _busy == null ? _pickRange : null,
                icon: const Icon(Icons.date_range),
                label: Text(tr('Changer')),
              ),
            ]),
            const SizedBox(height: 8),
            Text(tr('Synthèse, chiffre d\'affaires par jour, moyens de paiement, canaux, produits vendus et sessions de caisse.'),
                style: Theme.of(context).textTheme.bodySmall),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy == null ? () => Navigator.of(context).pop() : null,
          child: Text(tr('Fermer')),
        ),
        for (final (format, text, icon) in [
          ('xlsx', tr('Excel'), Icons.table_chart),
          ('pdf', tr('PDF'), Icons.picture_as_pdf),
        ])
          FilledButton.icon(
            onPressed: _busy == null ? () => _export(format) : null,
            icon: _busy == format
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(icon),
            label: Text(text),
          ),
      ],
    );
  }
}
