import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/platform_actions.dart';
import 'commission_pages.dart' show commissionStatusLabel;

/// Super administrateur : suivi des versements de commissions par les
/// entreprises clientes (payés, en attente, en retard), détaillé par
/// établissement avec les numéros de commande et les références de paiement.
/// Consultable à l'écran et exportable en Excel ou en PDF.

int _int(Object? v) => v is num ? v.toInt() : 0;

String _key(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// AAAA-MM-JJ → JJ/MM/AAAA.
String _fr(String day) {
  final p = day.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : day;
}

class RemittanceTrackingTab extends StatefulWidget {
  const RemittanceTrackingTab({super.key});

  @override
  State<RemittanceTrackingTab> createState() => _RemittanceTrackingTabState();
}

class _RemittanceTrackingTabState extends State<RemittanceTrackingTab> {
  String _from = _key(DateTime.now().subtract(const Duration(days: 90)));
  String _to = _key(DateTime.now());
  String? _companyId;
  String _status = 'all';
  bool _loading = false;
  String? _busyExport;
  String? _error;
  List<Map<String, dynamic>> _rows = [];
  List<Map<String, dynamic>> _companies = [];

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _companyList =
      FirebaseFirestore.instance.collection('companies').snapshots();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Map<String, dynamic> get _filters => {
        'from': _from,
        'to': _to,
        'status': _status,
        if (_companyId != null) 'companyId': _companyId,
      };

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await Api.instance.remittanceTrackingReport({..._filters, 'format': 'json'});
      if (!mounted) return;
      setState(() {
        _rows = [for (final x in (r['rows'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
        _companies = [for (final x in (r['companies'] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _export(String format) async {
    setState(() => _busyExport = format);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await Api.instance.remittanceTrackingReport({..._filters, 'format': format});
      if (!mounted) return;
      await saveFile(context, base64Decode('${r['base64']}'), '${r['fileName']}', '${r['mimeType']}');
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busyExport = null);
    }
  }

  Future<void> _pickPeriod() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: DateTime.parse(_from), end: DateTime.parse(_to)),
    );
    if (range == null) return;
    setState(() {
      _from = _key(range.start);
      _to = _key(range.end);
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _filtersBar(context),
          const SizedBox(height: 16),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
          if (_loading)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
          else ...[
            _kpis(context),
            const SizedBox(height: 20),
            _section(context, tr('Synthèse par entreprise'), _companiesTable(context)),
            const SizedBox(height: 20),
            _section(context, tr('Versements par établissement'), _detailTable(context)),
          ],
        ],
      ),
    );
  }

  Widget _filtersBar(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton.icon(
          onPressed: _pickPeriod,
          icon: const Icon(Icons.date_range),
          label: Text(tr('Du {0} au {1}', [_fr(_from), _fr(_to)])),
        ),
        SizedBox(
          width: 260,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _companyList,
            builder: (context, s) {
              final docs = [...?s.data?.docs]
                ..sort((a, b) => '${a.data()['commercialName'] ?? ''}'.compareTo('${b.data()['commercialName'] ?? ''}'));
              return DropdownButtonFormField<String?>(
                initialValue: _companyId,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Entreprise')),
                items: [
                  DropdownMenuItem<String?>(value: null, child: Text(tr('Toutes les entreprises'))),
                  for (final d in docs)
                    DropdownMenuItem<String?>(
                      value: d.id,
                      child: Text('${d.data()['commercialName'] ?? d.id}', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) {
                  setState(() => _companyId = v);
                  _load();
                },
              );
            },
          ),
        ),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'all', label: Text(tr('Tous'))),
            ButtonSegment(value: 'paid', label: Text(tr('Payées'))),
            ButtonSegment(value: 'pending', label: Text(tr('En attente'))),
            ButtonSegment(value: 'late', label: Text(tr('En retard'))),
            ButtonSegment(value: 'cancelled', label: Text(tr('Annulées'))),
          ],
          selected: {_status},
          onSelectionChanged: (s) {
            setState(() => _status = s.first);
            _load();
          },
        ),
        IconButton(tooltip: tr('Actualiser'), onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
        for (final (format, label, icon) in [
          ('xlsx', tr('Excel'), Icons.table_chart),
          ('pdf', tr('PDF'), Icons.picture_as_pdf),
        ])
          FilledButton.tonalIcon(
            onPressed: _busyExport == null && !_loading ? () => _export(format) : null,
            icon: _busyExport == format
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(icon),
            label: Text(tr('Exporter {0}', [label])),
          ),
      ],
    );
  }

  Widget _kpis(BuildContext context) {
    final paid = <String, int>{};
    final pending = <String, int>{};
    final overdue = <String, int>{};
    var overdueCount = 0;
    for (final c in _companies) {
      final cur = '${c['currency'] ?? ''}';
      paid[cur] = (paid[cur] ?? 0) + _int(c['paidAmount']);
      pending[cur] = (pending[cur] ?? 0) + _int(c['pendingAmount']);
      overdue[cur] = (overdue[cur] ?? 0) + _int(c['lateAmount']);
      overdueCount += _int(c['lateCount']);
    }
    String join(Map<String, int> m) {
      final parts = [for (final e in m.entries) if (e.value != 0) formatMoney(e.value, e.key)];
      return parts.isEmpty ? '0' : parts.join(' · ');
    }

    final payers = _companies.where((c) => _int(c['paidAmount']) > 0).map((c) => c['companyId']).toSet().length;
    return Wrap(spacing: 12, runSpacing: 12, children: [
      _Kpi(tr('Versé par les entreprises'), join(paid), Icons.verified, RestoColors.green),
      _Kpi(tr('Entreprises ayant versé'), '$payers', Icons.business, RestoColors.green),
      _Kpi(tr('En attente de versement'), join(pending), Icons.hourglass_top, RestoColors.yellowDark),
      _Kpi(tr('En retard ({0} demande(s))', [overdueCount]), join(overdue), Icons.warning_amber,
          overdueCount > 0 ? Colors.red.shade700 : RestoColors.ink),
    ]);
  }

  Widget _section(BuildContext context, String title, Widget child) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          child,
        ]),
      ),
    );
  }

  Widget _scroll(Widget table) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: table);

  Widget _companiesTable(BuildContext context) {
    if (_companies.isEmpty) return Text(tr('Aucune demande de reversement sur cette période.'));
    return _scroll(DataTable(
      columns: [
        DataColumn(label: Text(tr('Entreprise'))),
        DataColumn(label: Text(tr('Demandes')), numeric: true),
        DataColumn(label: Text(tr('Versé')), numeric: true),
        DataColumn(label: Text(tr('En attente')), numeric: true),
        DataColumn(label: Text(tr('En retard')), numeric: true),
        DataColumn(label: Text(tr('Retard max (jours)')), numeric: true),
        DataColumn(label: Text(tr('Dernier versement'))),
      ],
      rows: [
        for (final c in _companies)
          DataRow(cells: [
            DataCell(Text('${c['companyName'] ?? ''}')),
            DataCell(Text('${_int(c['requests'])}')),
            DataCell(Text(formatMoney(_int(c['paidAmount']), '${c['currency']}'))),
            DataCell(Text(formatMoney(_int(c['pendingAmount']), '${c['currency']}'))),
            DataCell(Text(
              formatMoney(_int(c['lateAmount']), '${c['currency']}'),
              style: _int(c['lateAmount']) > 0 ? TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold) : null,
            )),
            DataCell(Text(_int(c['maxDaysLate']) > 0 ? '${_int(c['maxDaysLate'])}' : '—')),
            DataCell(Text('${c['lastPaidDate'] ?? ''}'.isEmpty ? '—' : _fr('${c['lastPaidDate']}'))),
          ]),
      ],
    ));
  }

  Widget _detailTable(BuildContext context) {
    if (_rows.isEmpty) return Text(tr('Aucun versement pour ces critères.'));
    final red = TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.bold);
    return _scroll(DataTable(
      dataRowMinHeight: 48,
      dataRowMaxHeight: double.infinity,
      columns: [
        DataColumn(label: Text(tr('N° demande'))),
        DataColumn(label: Text(tr('Entreprise'))),
        DataColumn(label: Text(tr('Établissement'))),
        DataColumn(label: Text(tr('Montant')), numeric: true),
        DataColumn(label: Text(tr('Commandes incluses'))),
        DataColumn(label: Text(tr('Statut'))),
        DataColumn(label: Text(tr('Demandée le'))),
        DataColumn(label: Text(tr('Échéance'))),
        DataColumn(label: Text(tr('Payée le'))),
        DataColumn(label: Text(tr('Retard')), numeric: true),
        DataColumn(label: Text(tr('Moyen'))),
        DataColumn(label: Text(tr('Référence de paiement'))),
      ],
      rows: [
        for (final r in _rows)
          DataRow(cells: [
            DataCell(SelectableText('${r['reference'] ?? ''}')),
            DataCell(Text('${r['companyName'] ?? ''}')),
            DataCell(Text('${r['restaurantName'] ?? ''}')),
            DataCell(Text(formatMoney(_int(r['amount']), '${r['currency']}'))),
            DataCell(Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: SizedBox(
                width: 240,
                child: SelectableText(
                  [for (final o in (r['orders'] as List? ?? const [])) 'n° $o'].join(', '),
                ),
              ),
            )),
            DataCell(_StatusChip('${r['status']}', r['late'] == true)),
            DataCell(Text(_fr('${r['requestedDate'] ?? ''}'))),
            DataCell(Text(_fr('${r['dueDate'] ?? ''}'), style: r['late'] == true ? red : null)),
            DataCell(Text('${r['paidDate'] ?? ''}'.isEmpty ? '—' : _fr('${r['paidDate']}'))),
            DataCell(Text(
              _int(r['daysLate']) > 0 ? tr('{0} j', [_int(r['daysLate'])]) : '—',
              style: _int(r['daysLate']) > 0 ? red : null,
            )),
            DataCell(Text('${r['method'] ?? ''}'.isEmpty ? '—' : '${r['method']}')),
            DataCell(SizedBox(
              width: 180,
              child: SelectableText('${r['paymentReference'] ?? ''}'.isEmpty ? '—' : '${r['paymentReference']}'),
            )),
          ]),
      ],
    ));
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip(this.status, this.overdue);
  final String status;
  final bool overdue;

  @override
  Widget build(BuildContext context) {
    final color = overdue && status != 'paid'
        ? Colors.red.shade700
        : switch (status) {
            'paid' => RestoColors.green,
            'declared' => RestoColors.blue,
            'requested' => RestoColors.yellowDark,
            _ => Colors.grey,
          };
    final label = overdue && status != 'paid'
        ? tr('{0} · en retard', [commissionStatusLabel(status)])
        : overdue
            ? tr('{0} · payée en retard', [commissionStatusLabel(status)])
            : commissionStatusLabel(status);
    return Chip(
      label: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
      side: BorderSide(color: color),
      backgroundColor: Colors.white,
      visualDensity: VisualDensity.compact,
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Icon(icon, color: color, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: Theme.of(context).textTheme.bodyMedium),
                Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(color: color)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
