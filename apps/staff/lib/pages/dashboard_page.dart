import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';
import 'cashier_page.dart' show paymentMethodLabels;

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Jour au format AAAA-MM-JJ. La Guinée et le Sénégal sont à UTC+0 toute
/// l'année : le jour UTC est donc le jour d'activité du restaurant.
String _dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Totaux d'une période, additionnés à partir des documents du jour.
class PeriodStats {
  int revenue = 0;
  int ordersCount = 0;
  int paidOrders = 0;
  int paidOrdersTotal = 0;
  int vatCollected = 0;
  int refundsTotal = 0;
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

  RestaurantDoc get _restaurant {
    for (final r in widget.restaurants) {
      if (r.id == _restaurantId) return r;
    }
    return widget.restaurants.first;
  }

  List<String> get _dayKeys {
    final today = DateTime.now().toUtc();
    return [
      for (var i = _days - 1; i >= 0; i--) _dayKey(today.subtract(Duration(days: i))),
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
                  _Kpi(tr('Chiffre d\'affaires net'), m(stats.revenue), Icons.payments),
                  _Kpi(tr('Commandes'), '${stats.ordersCount}', Icons.receipt_long),
                  _Kpi(tr('Panier moyen'), m(stats.averageBasket), Icons.shopping_basket),
                  _Kpi(tr('TVA collectée'), m(stats.vatCollected), Icons.account_balance),
                  _Kpi(tr('Remboursements'), m(stats.refundsTotal), Icons.undo),
                  _Kpi(tr('Annulations'), '${stats.cancelledCount}', Icons.cancel_outlined),
                ]),
                if (_days > 1) ...[
                  const SizedBox(height: 24),
                  Text(tr('Chiffre d\'affaires par jour'),
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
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
                                    color: Theme.of(context).colorScheme.primary,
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
                ],
                const SizedBox(height: 24),
                Text(tr('Par moyen de paiement'), style: Theme.of(context).textTheme.titleMedium),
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
                        ),
                      ),
                      SizedBox(
                          width: 140,
                          child: Text(m(e.value), textAlign: TextAlign.right)),
                    ]),
                  ),
                const SizedBox(height: 24),
                Text(tr('Commandes par canal'), style: Theme.of(context).textTheme.titleMedium),
                Wrap(spacing: 8, children: [
                  for (final e in stats.byChannel.entries)
                    Chip(label: Text('${channelLabels[e.key] ?? e.key} : ${e.value}')),
                ]),
                const SizedBox(height: 24),
                Text(tr('Produits les plus vendus'), style: Theme.of(context).textTheme.titleMedium),
                if (products.isEmpty) Text(tr('Aucune commande soldée sur la période.')),
                for (final p in products.take(10))
                  ListTile(
                    dense: true,
                    title: Text(p.name),
                    subtitle: Text(tr('{0} vendu(s)', [p.quantity])),
                    trailing: Text(m(p.amount)),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Text(tr('Dernières sessions de caisse'), style: Theme.of(context).textTheme.titleMedium),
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
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 220,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(height: 8),
              Text(label, style: theme.textTheme.bodyMedium),
              Text(value, style: theme.textTheme.headlineSmall),
            ],
          ),
        ),
      ),
    );
  }
}
