import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/platform_actions.dart';
import '../widgets/form_dialog.dart';

/// Commission de la plateforme (frais de service payés par les clients,
/// perçus par les restaurants pour le compte de l'éditeur, puis reversés).
///  - CommissionAdminTab : espace super administrateur ;
///  - CompanyCommissionTab : vue de l'entreprise (demandes à payer).

int _int(Object? v) => v is num ? v.toInt() : 0;

String _key(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _today() => _key(DateTime.now().toUtc());

String commissionStatusLabel(String status) => switch (status) {
      'collected' => tr('À réclamer'),
      'requested' => tr('Réclamée'),
      'declared' => tr('Déclarée payée'),
      'paid' => tr('Payée'),
      'remitted' => tr('Reversée'),
      'waived' => tr('Abandonnée'),
      'cancelled' => tr('Annulée'),
      _ => status,
    };

Color _statusColor(String status, {bool overdue = false}) {
  if (overdue) return Colors.red.shade700;
  return switch (status) {
    'paid' || 'remitted' => RestoColors.green,
    'declared' => RestoColors.blue,
    'requested' => RestoColors.yellowDark,
    'waived' || 'cancelled' => Colors.grey,
    _ => RestoColors.ink,
  };
}

bool _overdue(Map<String, dynamic> r) =>
    (r['status'] == 'requested' || r['status'] == 'declared') &&
    '${r['dueDate'] ?? ''}'.isNotEmpty &&
    '${r['dueDate']}'.compareTo(_today()) < 0;

/// Montants par devise : « 12 500 GNF · 3 000 XOF ».
String _byCurrency(Map<String, int> m) =>
    m.isEmpty ? '0' : m.entries.map((e) => formatMoney(e.value, e.key)).join(' · ');

void _add(Map<String, int> m, String currency, int v) => m[currency] = (m[currency] ?? 0) + v;

Future<void> _toast(BuildContext context, Future<Map<String, dynamic>> Function() call, String ok) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await call();
    messenger.showSnackBar(SnackBar(content: Text(ok)));
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.toString())));
  }
}

// ===========================================================================
// Espace super administrateur
// ===========================================================================
class CommissionAdminTab extends StatefulWidget {
  const CommissionAdminTab({super.key});

  @override
  State<CommissionAdminTab> createState() => _CommissionAdminTabState();
}

class _CommissionAdminTabState extends State<CommissionAdminTab> {
  String? _company; // filtre
  String? _status;

  final _settings = FirebaseFirestore.instance.collection('platform').doc('settings').snapshots();
  final _entries = FirebaseFirestore.instance
      .collection('commissions')
      .orderBy('createdAt', descending: true)
      .limit(1000)
      .snapshots();
  final _remittances = FirebaseFirestore.instance
      .collection('commission_remittances')
      .orderBy('requestedAt', descending: true)
      .limit(300)
      .snapshots();
  final _companies = FirebaseFirestore.instance.collection('companies').snapshots();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _settings,
      builder: (context, settingsSnap) {
        final settings = Map<String, dynamic>.from((settingsSnap.data?.data()?['commission'] as Map?) ?? const {});
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _companies,
          builder: (context, companiesSnap) {
            final companies = companiesSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _entries,
              builder: (context, entriesSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _remittances,
                builder: (context, remSnap) {
                  final entries = (entriesSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                      .where((d) => _company == null || d.data()['companyId'] == _company)
                      .toList();
                  final rems = (remSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                      .where((d) => _company == null || d.data()['companyId'] == _company)
                      .toList();
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    _settingsCard(context, settings, companies),
                    const SizedBox(height: 16),
                    _overview(context, entries.map((d) => d.data()).toList(), rems.map((d) => d.data()).toList()),
                    const SizedBox(height: 16),
                    _filters(context, companies),
                    const SizedBox(height: 8),
                    _section(context, tr('Demandes de reversement'), action: FilledButton.tonalIcon(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => _NewRemittanceDialog(companies: companies, dueDays: _int(settings['schedule']?['dueDays'] ?? 7)),
                      ),
                      icon: const Icon(Icons.request_page_outlined),
                      label: Text(tr('Nouvelle demande')),
                    )),
                    if (rems.isEmpty) Text(tr('Aucune demande de reversement.')),
                    for (final r in rems) _remittanceTile(context, r),
                    const SizedBox(height: 16),
                    _section(context, tr('Transactions')),
                    if (entriesSnap.hasError) Text(tr('Erreur : {0}', [entriesSnap.error])),
                    if (entries.isEmpty) Text(tr('Aucune commission perçue pour le moment.')),
                    for (final e in entries.where((d) => _status == null || d.data()['status'] == _status).take(300))
                      _entryTile(context, e),
                  ]);
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _section(BuildContext context, String title, {Widget? action}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
          if (action != null) action,
        ]),
      );

  Widget _settingsCard(BuildContext context, Map<String, dynamic> s, List<QueryDocumentSnapshot<Map<String, dynamic>>> companies) {
    final enabled = s['enabled'] == true;
    final fixed = Map<String, dynamic>.from((s['fixedByCurrency'] as Map?) ?? const {});
    final schedule = Map<String, dynamic>.from((s['schedule'] as Map?) ?? const {});
    final percent = _int(s['percentBp']) / 100;
    final scheduleText = switch ('${schedule['frequency'] ?? 'manual'}') {
      'weekly' => tr('Demandes automatiques chaque semaine (jour {0}), à payer sous {1} jours', [schedule['weekday'] ?? 1, schedule['dueDays'] ?? 7]),
      'monthly' => tr('Demandes automatiques le {0} de chaque mois, à payer sous {1} jours', [schedule['monthDay'] ?? 1, schedule['dueDays'] ?? 7]),
      _ => tr('Demandes manuelles'),
    };
    final exceptions = companies.where((c) => c.data()['commissionOverride'] is Map).toList();
    return FramedCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.account_balance_wallet, color: RestoColors.green, size: 32),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Commission de la plateforme'), style: Theme.of(context).textTheme.titleLarge)),
          Chip(label: Text(enabled ? tr('Active') : tr('Désactivée'))),
          IconButton(
            tooltip: tr('Modifier'),
            icon: const Icon(Icons.edit),
            onPressed: () => showDialog<void>(context: context, builder: (_) => _SettingsDialog(current: s)),
          ),
        ]),
        Text(tr('Frais de service inclus dans le montant payé par le client et collectés par le restaurant pour votre compte.')),
        const SizedBox(height: 8),
        Text(tr('Pourcentage : {0} %', [percent.toStringAsFixed(percent % 1 == 0 ? 0 : 2)])),
        Text(tr('Montant fixe par commande : {0}', [
          fixed.isEmpty ? tr('aucun') : fixed.entries.map((e) => formatMoney(_int(e.value), e.key)).join(' · '),
        ])),
        Text(s['showOnOrders'] == false
            ? tr('Inclus dans le montant à payer, sans ligne de détail dans le panier (détaillés sur l\'addition et le ticket)')
            : tr('Inclus dans le montant à payer et détaillés dans le panier, sur l\'addition et le ticket')),
        Text(scheduleText),
        if (exceptions.isNotEmpty)
          Text(tr('Exceptions : {0}', [
            exceptions.map((c) {
              final o = c.data()['commissionOverride'] as Map;
              return o['mode'] == 'exempt'
                  ? '${c.data()['commercialName']} (${tr('exonérée')})'
                  : '${c.data()['commercialName']} (${_int(o['percentBp']) / 100} % + ${_int(o['fixed'])})';
            }).join(' · '),
          ])),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
            onPressed: () => _runCycle(context),
            icon: const Icon(Icons.send),
            label: Text(tr('Émettre les demandes maintenant')),
          ),
          OutlinedButton.icon(
            onPressed: () => showDialog<void>(context: context, builder: (_) => const CommissionExportDialog()),
            icon: const Icon(Icons.download),
            label: Text(tr('Extraire (Excel, PDF)')),
          ),
        ]),
      ]),
    );
  }

  /// Demandes pour toutes les entreprises, commissions du jour comprises.
  Future<void> _runCycle(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await Api.instance.runRemittanceCycle();
      final n = _int(r['created']);
      messenger.showSnackBar(SnackBar(
        content: Text(n == 0
            ? tr('Aucune commission à réclamer pour le moment.')
            : tr('{0} demande(s) de reversement envoyée(s) aux entreprises.', [n])),
      ));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Widget _overview(BuildContext context, List<Map<String, dynamic>> entries, List<Map<String, dynamic>> rems) {
    final collected = <String, int>{}, toRequest = <String, int>{}, remitted = <String, int>{};
    for (final e in entries) {
      final c = '${e['currency']}';
      if (e['status'] == 'waived') continue;
      _add(collected, c, _int(e['amount']));
      if (e['status'] == 'collected') _add(toRequest, c, _int(e['amount']));
      if (e['status'] == 'remitted') _add(remitted, c, _int(e['amount']));
    }
    final awaiting = <String, int>{}, overdue = <String, int>{};
    for (final r in rems) {
      if (r['status'] == 'requested' || r['status'] == 'declared') _add(awaiting, '${r['currency']}', _int(r['amount']));
      if (_overdue(r)) _add(overdue, '${r['currency']}', _int(r['amount']));
    }
    Widget kpi(String label, String value, IconData icon, {Color? color}) => SizedBox(
          width: 260,
          child: FramedCard(
            borderWidth: 3,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(icon, color: color ?? RestoColors.green, size: 30),
              title: Text(label),
              subtitle: Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color)),
            ),
          ),
        );
    return Wrap(spacing: 12, runSpacing: 12, children: [
      kpi(tr('Perçu par les restaurants'), _byCurrency(collected), Icons.savings),
      kpi(tr('À réclamer'), _byCurrency(toRequest), Icons.hourglass_empty),
      kpi(tr('Réclamé, en attente'), _byCurrency(awaiting), Icons.request_page, color: RestoColors.blue),
      kpi(tr('En retard'), _byCurrency(overdue), Icons.warning_amber, color: overdue.isEmpty ? null : Colors.red.shade700),
      kpi(tr('Encaissé (collecté)'), _byCurrency(remitted), Icons.check_circle),
    ]);
  }

  Widget _filters(BuildContext context, List<QueryDocumentSnapshot<Map<String, dynamic>>> companies) {
    final sorted = [...companies]..sort((a, b) => '${a.data()['commercialName']}'.compareTo('${b.data()['commercialName']}'));
    return Wrap(spacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
      DropdownButton<String?>(
        value: _company,
        hint: Text(tr('Toutes les entreprises')),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(tr('Toutes les entreprises'))),
          for (final c in sorted) DropdownMenuItem<String?>(value: c.id, child: Text('${c.data()['commercialName']}')),
        ],
        onChanged: (v) => setState(() => _company = v),
      ),
      DropdownButton<String?>(
        value: _status,
        hint: Text(tr('Tous les statuts')),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(tr('Tous les statuts'))),
          for (final s in ['collected', 'requested', 'remitted', 'waived'])
            DropdownMenuItem<String?>(value: s, child: Text(commissionStatusLabel(s))),
        ],
        onChanged: (v) => setState(() => _status = v),
      ),
    ]);
  }

  Widget _remittanceTile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final r = d.data();
    final status = '${r['status']}';
    final isLate = _overdue(r);
    final declared = r['declared'] as Map?;
    final paid = r['paid'] as Map?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FramedCard(
        borderWidth: 3,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.request_page, color: _statusColor(status, overdue: isLate), size: 30),
          title: Text('${r['companyName']} · ${formatMoney(_int(r['amount']), '${r['currency']}')}'),
          subtitle: Text([
            tr('Commissions du {0} au {1} ({2} paiement(s))', [r['periodFrom'], r['periodTo'], r['entriesCount']]),
            tr('Échéance : {0}', [r['dueDate'] ?? '—']) + (isLate ? ' · ${tr('EN RETARD')}' : ''),
            if (declared != null) tr('Déclarée par l\'entreprise : {0} {1}', [declared['method'] ?? '', declared['reference'] ?? '']),
            if (paid != null) tr('Encaissée : {0} {1}', [paid['method'] ?? '', paid['reference'] ?? '']),
            if (r['cancelReason'] != null) tr('Motif : {0}', [r['cancelReason']]),
          ].join('\n')),
          isThreeLine: true,
          trailing: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Chip(
              label: Text(isLate ? tr('En retard') : commissionStatusLabel(status)),
              labelStyle: TextStyle(color: _statusColor(status, overdue: isLate), fontWeight: FontWeight.w700),
            ),
            if (status == 'requested' || status == 'declared') ...[
              FilledButton(
                onPressed: () => _confirm(context, d.id, declared),
                child: Text(tr('Encaissée')),
              ),
              IconButton(
                tooltip: tr('Annuler la demande'),
                icon: const Icon(Icons.cancel_outlined),
                onPressed: () => _cancel(context, d.id),
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _entryTile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final e = d.data();
    final status = '${e['status']}';
    return ListTile(
      dense: true,
      leading: Icon(Icons.receipt_long, color: _statusColor(status)),
      title: Text('${e['businessDate']} · ${e['companyName']} · ${e['restaurantName']} · '
          '${tr('commande n° {0}', [e['orderNumber'] ?? ''])}'),
      subtitle: Text(tr('Commission {0} sur une commande de {1} · {2}', [
        formatMoney(_int(e['amount']), '${e['currency']}'),
        formatMoney(_int(e['orderTotal']), '${e['currency']}'),
        commissionStatusLabel(status),
      ])),
      trailing: status == 'collected'
          ? TextButton(onPressed: () => _waive(context, d.id), child: Text(tr('Abandonner')))
          : null,
    );
  }

  Future<void> _confirm(BuildContext context, String id, Map? declared) async {
    final method = TextEditingController(text: '${declared?['method'] ?? ''}');
    final reference = TextEditingController(text: '${declared?['reference'] ?? ''}');
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Confirmer l\'encaissement'),
        submitLabel: tr('Confirmer'),
        fieldsBuilder: (_) => [
          Text(tr('Les commissions de cette demande passent à « Reversée ».')),
          requiredField(method, tr('Moyen (virement, Orange Money…)'), optional: true),
          requiredField(reference, tr('Référence du paiement'), optional: true),
        ],
        onSubmit: () => Api.instance.confirmRemittance({
          'remittanceId': id,
          if (method.text.trim().isNotEmpty) 'method': method.text.trim(),
          if (reference.text.trim().isNotEmpty) 'reference': reference.text.trim(),
        }),
      ),
    );
  }

  Future<void> _cancel(BuildContext context, String id) async {
    final reason = TextEditingController();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Annuler la demande'),
        submitLabel: tr('Annuler la demande'),
        fieldsBuilder: (_) => [
          Text(tr('Les commissions redeviennent « À réclamer » et pourront figurer dans une prochaine demande.')),
          requiredField(reason, tr('Motif'), minLength: 3),
        ],
        onSubmit: () => Api.instance.cancelRemittance({'remittanceId': id, 'reason': reason.text.trim()}),
      ),
    );
  }

  Future<void> _waive(BuildContext context, String id) async {
    final reason = TextEditingController();
    await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Abandonner cette commission'),
        submitLabel: tr('Abandonner'),
        fieldsBuilder: (_) => [
          Text(tr('Elle ne sera pas réclamée au restaurant (remboursement du client, geste commercial…).')),
          requiredField(reason, tr('Motif'), minLength: 3),
        ],
        onSubmit: () => Api.instance.waiveCommission({'commissionId': id, 'reason': reason.text.trim()}),
      ),
    );
  }
}

class _SettingsDialog extends StatefulWidget {
  const _SettingsDialog({required this.current});
  final Map<String, dynamic> current;

  @override
  State<_SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<_SettingsDialog> {
  late bool _enabled = widget.current['enabled'] == true;
  late bool _show = widget.current['showOnOrders'] != false;
  late final _percent = TextEditingController(text: '${_int(widget.current['percentBp']) / 100}'.replaceAll(RegExp(r'\.0$'), ''));
  late final _fixed = TextEditingController(
    text: ((widget.current['fixedByCurrency'] as Map?) ?? const {}).entries.map((e) => '${e.key} ${e.value}').join(', '),
  );
  late final Map<String, dynamic> _schedule = Map<String, dynamic>.from((widget.current['schedule'] as Map?) ?? const {});
  late String _frequency = '${_schedule['frequency'] ?? 'manual'}';
  late int _weekday = _int(_schedule['weekday'] ?? 1).clamp(1, 7);
  late final _monthDay = TextEditingController(text: '${_schedule['monthDay'] ?? 1}');
  late final _dueDays = TextEditingController(text: '${_schedule['dueDays'] ?? 7}');

  /// « GNF 1000, XOF 100 » → {GNF: 1000, XOF: 100}.
  static Map<String, int>? parseFixed(String text) {
    final out = <String, int>{};
    for (final part in text.split(RegExp(r'[,;\n]')).map((p) => p.trim()).where((p) => p.isNotEmpty)) {
      final m = RegExp(r'^([A-Za-z]{3})\s*[:=]?\s*([\d\s]+)$').firstMatch(part);
      if (m == null) return null;
      out[m.group(1)!.toUpperCase()] = int.parse(m.group(2)!.replaceAll(' ', ''));
    }
    return out;
  }

  int? get _bp {
    final p = double.tryParse(_percent.text.trim().replaceAll(',', '.'));
    if (p == null || p < 0 || p > 50) return null;
    return (p * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final days = [tr('lundi'), tr('mardi'), tr('mercredi'), tr('jeudi'), tr('vendredi'), tr('samedi'), tr('dimanche')];
    return FormDialog(
      title: tr('Commission de la plateforme'),
      submitLabel: tr('Enregistrer'),
      fieldsBuilder: (_) => [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Appliquer une commission sur les commandes')),
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        TextFormField(
          controller: _percent,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: tr('Pourcentage du total de la commande (%)'), helperText: tr('Ex. 2,5 ; 0 pour aucun')),
          validator: (_) => _bp == null ? tr('Entre 0 et 50') : null,
        ),
        TextFormField(
          controller: _fixed,
          decoration: InputDecoration(
            labelText: tr('Montant fixe par commande, par devise'),
            hintText: 'GNF 1000, XOF 100',
            helperText: tr('Vide = pas de montant fixe. Une devise absente n\'a pas de montant fixe.'),
            helperMaxLines: 2,
          ),
          validator: (v) => parseFixed(v ?? '') == null ? tr('Format attendu : GNF 1000, XOF 100') : null,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Afficher le détail des frais dans le panier du client')),
          subtitle: Text(tr('Le montant à payer les inclut toujours ; ils figurent aussi sur l\'addition et le ticket.')),
          value: _show,
          onChanged: (v) => setState(() => _show = v),
        ),
        const Divider(),
        Text(tr('Calendrier des demandes de reversement'), style: Theme.of(context).textTheme.titleSmall),
        DropdownButtonFormField<String>(
          initialValue: _frequency,
          items: [
            DropdownMenuItem(value: 'manual', child: Text(tr('Manuel (je lance les demandes)'))),
            DropdownMenuItem(value: 'weekly', child: Text(tr('Chaque semaine'))),
            DropdownMenuItem(value: 'monthly', child: Text(tr('Chaque mois'))),
          ],
          onChanged: (v) => setState(() => _frequency = v ?? 'manual'),
        ),
        if (_frequency == 'weekly')
          DropdownButtonFormField<int>(
            initialValue: _weekday,
            decoration: InputDecoration(labelText: tr('Jour de la semaine')),
            items: [for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text(days[i - 1]))],
            onChanged: (v) => setState(() => _weekday = v ?? 1),
          ),
        if (_frequency == 'monthly')
          TextFormField(
            controller: _monthDay,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: tr('Jour du mois (1 à 28)')),
            validator: (v) {
              final n = int.tryParse(v ?? '') ?? 0;
              return n >= 1 && n <= 28 ? null : tr('Entre 1 et 28');
            },
          ),
        TextFormField(
          controller: _dueDays,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: tr('Délai de paiement accordé (jours)')),
          validator: (v) {
            final n = int.tryParse(v ?? '') ?? -1;
            return n >= 0 && n <= 90 ? null : tr('Entre 0 et 90');
          },
        ),
      ],
      onSubmit: () => Api.instance.saveCommissionSettings({
        'enabled': _enabled,
        'percentBp': _bp ?? 0,
        'fixedByCurrency': parseFixed(_fixed.text) ?? {},
        'showOnOrders': _show,
        'schedule': {
          'frequency': _frequency,
          'weekday': _weekday,
          'monthDay': int.tryParse(_monthDay.text) ?? 1,
          'dueDays': int.tryParse(_dueDays.text) ?? 7,
        },
      }),
    );
  }
}

class _NewRemittanceDialog extends StatefulWidget {
  const _NewRemittanceDialog({required this.companies, required this.dueDays});
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> companies;
  final int dueDays;

  @override
  State<_NewRemittanceDialog> createState() => _NewRemittanceDialogState();
}

class _NewRemittanceDialogState extends State<_NewRemittanceDialog> {
  String? _companyId;
  String _upTo = _key(DateTime.now().toUtc());
  late final _dueDays = TextEditingController(text: '${widget.dueDays}');
  final _note = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: tr('Nouvelle demande de reversement'),
      submitLabel: tr('Envoyer la demande'),
      fieldsBuilder: (_) => [
        DropdownButtonFormField<String>(
          initialValue: _companyId,
          decoration: InputDecoration(labelText: tr('Entreprise')),
          items: [
            for (final c in widget.companies)
              DropdownMenuItem(value: c.id, child: Text('${c.data()['commercialName']}')),
          ],
          onChanged: (v) => setState(() => _companyId = v),
          validator: (v) => v == null ? tr('Champ obligatoire') : null,
        ),
        Row(children: [
          Expanded(child: Text(tr('Commissions perçues jusqu\'au {0} inclus', [_upTo]))),
          TextButton(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                firstDate: DateTime(2025),
                lastDate: DateTime.now(),
                initialDate: DateTime.parse(_upTo),
              );
              if (picked != null) setState(() => _upTo = _key(picked));
            },
            child: Text(tr('Changer')),
          ),
        ]),
        TextFormField(
          controller: _dueDays,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: tr('Délai de paiement accordé (jours)')),
        ),
        TextFormField(controller: _note, decoration: InputDecoration(labelText: tr('Message à l\'entreprise (facultatif)'))),
      ],
      onSubmit: () => Api.instance.createRemittance({
        'companyId': _companyId,
        'upTo': _upTo,
        'dueDays': int.tryParse(_dueDays.text) ?? widget.dueDays,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      }),
    );
  }
}

/// Export Excel / PDF des commissions (super administrateur).
class CommissionExportDialog extends StatefulWidget {
  const CommissionExportDialog({super.key, this.companyId});
  final String? companyId;

  @override
  State<CommissionExportDialog> createState() => _CommissionExportDialogState();
}

class _CommissionExportDialogState extends State<CommissionExportDialog> {
  late String _from = _key(DateTime.now().subtract(const Duration(days: 30)));
  late String _to = _key(DateTime.now());
  String? _busy;
  String? _error;

  Future<void> _pick() async {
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
  }

  Future<void> _export(String format) async {
    setState(() {
      _busy = format;
      _error = null;
    });
    try {
      final r = await Api.instance.exportCommissions({
        'from': _from,
        'to': _to,
        'format': format,
        if (widget.companyId != null) 'companyId': widget.companyId,
      });
      if (!mounted) return;
      await saveFile(context, base64Decode('${r['base64']}'), '${r['fileName']}', '${r['mimeType']}');
      if (mounted) Navigator.of(context).pop();
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('Extraire les commissions')),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(tr('Période : du {0} au {1}', [_from, _to]))),
            TextButton.icon(onPressed: _busy == null ? _pick : null, icon: const Icon(Icons.date_range), label: Text(tr('Changer'))),
          ]),
          Text(tr('Synthèse par entreprise, transactions et demandes de reversement.'),
              style: Theme.of(context).textTheme.bodySmall),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ]),
      ),
      actions: [
        TextButton(onPressed: _busy == null ? () => Navigator.of(context).pop() : null, child: Text(tr('Fermer'))),
        for (final (format, label, icon) in [('xlsx', tr('Excel'), Icons.table_chart), ('pdf', tr('PDF'), Icons.picture_as_pdf)])
          FilledButton.icon(
            onPressed: _busy == null ? () => _export(format) : null,
            icon: _busy == format
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(icon),
            label: Text(label),
          ),
      ],
    );
  }
}

/// Super administrateur : commission particulière d'une entreprise.
class CompanyCommissionDialog extends StatefulWidget {
  const CompanyCommissionDialog({super.key, required this.company});
  final DocumentSnapshot<Map<String, dynamic>> company;

  @override
  State<CompanyCommissionDialog> createState() => _CompanyCommissionDialogState();
}

class _CompanyCommissionDialogState extends State<CompanyCommissionDialog> {
  late final Map<String, dynamic> _o =
      Map<String, dynamic>.from((widget.company.data()?['commissionOverride'] as Map?) ?? const {});
  late String _mode = '${_o['mode'] ?? 'default'}';
  late final _percent = TextEditingController(text: '${_int(_o['percentBp']) / 100}'.replaceAll(RegExp(r'\.0$'), ''));
  late final _fixed = TextEditingController(text: '${_int(_o['fixed'])}');

  @override
  Widget build(BuildContext context) {
    final currency = '${widget.company.data()?['currency'] ?? ''}';
    return FormDialog(
      title: tr('Commission de {0}', [widget.company.data()?['commercialName'] ?? '']),
      submitLabel: tr('Enregistrer'),
      fieldsBuilder: (_) => [
        for (final (value, label) in [
          ('default', tr('Réglage général de la plateforme')),
          ('custom', tr('Taux particulier')),
          ('exempt', tr('Exonérée (aucune commission)')),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(_mode == value ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: _mode == value ? RestoColors.green : null),
            title: Text(label),
            onTap: () => setState(() => _mode = value),
          ),
        if (_mode == 'custom') ...[
          TextFormField(
            controller: _percent,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('Pourcentage (%)')),
            validator: (v) {
              final p = double.tryParse((v ?? '').replaceAll(',', '.'));
              return p == null || p < 0 || p > 50 ? tr('Entre 0 et 50') : null;
            },
          ),
          TextFormField(
            controller: _fixed,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: tr('Montant fixe par commande ({0})', [currency])),
          ),
        ],
      ],
      onSubmit: () => Api.instance.setCompanyCommission({
        'companyId': widget.company.id,
        'mode': _mode,
        if (_mode == 'custom') ...{
          'percentBp': ((double.tryParse(_percent.text.replaceAll(',', '.')) ?? 0) * 100).round(),
          'fixed': int.tryParse(_fixed.text) ?? 0,
        },
      }),
    );
  }
}

// ===========================================================================
// Vue de l'entreprise : demandes de reversement à payer
// ===========================================================================
class CompanyCommissionTab extends StatelessWidget {
  const CompanyCommissionTab({super.key, required this.companyId});
  final String companyId;

  @override
  Widget build(BuildContext context) {
    final rems = FirebaseFirestore.instance
        .collection('commission_remittances')
        .where('companyId', isEqualTo: companyId)
        .orderBy('requestedAt', descending: true)
        .limit(100)
        .snapshots();
    final entries = FirebaseFirestore.instance
        .collection('commissions')
        .where('companyId', isEqualTo: companyId)
        .orderBy('createdAt', descending: true)
        .limit(300)
        .snapshots();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: rems,
      builder: (context, remSnap) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: entries,
        builder: (context, entSnap) {
          if (remSnap.hasError || entSnap.hasError) {
            return Center(child: Text(tr('Erreur : {0}', [remSnap.error ?? entSnap.error])));
          }
          final rs = remSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final es = entSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
          final toPay = <String, int>{}, notYet = <String, int>{};
          for (final r in rs) {
            if (r.data()['status'] == 'requested') _add(toPay, '${r.data()['currency']}', _int(r.data()['amount']));
          }
          for (final e in es) {
            if (e.data()['status'] == 'collected') _add(notYet, '${e.data()['currency']}', _int(e.data()['amount']));
          }
          return ListView(padding: const EdgeInsets.all(16), children: [
            FramedCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Commission de la plateforme'), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(tr('Les frais de service de la plateforme sont inclus dans le montant payé par vos clients. Vos caisses les collectent pour le compte de l\'éditeur, puis les lui reversent sur demande. Ils ne font pas partie de votre chiffre d\'affaires.')),
                const SizedBox(height: 8),
                Text(tr('À payer maintenant : {0}', [_byCurrency(toPay)]), style: Theme.of(context).textTheme.titleMedium),
                Text(tr('Perçu, pas encore réclamé : {0}', [_byCurrency(notYet)])),
              ]),
            ),
            const SizedBox(height: 16),
            Text(tr('Demandes de reversement'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            if (rs.isEmpty) Text(tr('Aucune demande de reversement.')),
            for (final d in rs) _tile(context, d),
            const SizedBox(height: 16),
            Text(tr('Dernières commissions perçues'), style: Theme.of(context).textTheme.titleLarge),
            for (final d in es.take(100))
              ListTile(
                dense: true,
                title: Text('${d.data()['businessDate']} · ${d.data()['restaurantName']} · '
                    '${tr('commande n° {0}', [d.data()['orderNumber'] ?? ''])}'),
                trailing: Text('${formatMoney(_int(d.data()['amount']), '${d.data()['currency']}')} · '
                    '${commissionStatusLabel('${d.data()['status']}')}'),
              ),
          ]);
        },
      ),
    );
  }

  Widget _tile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final r = d.data();
    final status = '${r['status']}';
    final isLate = _overdue(r);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FramedCard(
        borderWidth: 3,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.request_page, color: _statusColor(status, overdue: isLate), size: 30),
          title: Text(formatMoney(_int(r['amount']), '${r['currency']}')),
          subtitle: Text([
            tr('Commissions du {0} au {1} ({2} paiement(s))', [r['periodFrom'], r['periodTo'], r['entriesCount']]),
            tr('Échéance : {0}', [r['dueDate'] ?? '—']) + (isLate ? ' · ${tr('EN RETARD')}' : ''),
            if (r['note'] != null) '${r['note']}',
          ].join('\n')),
          isThreeLine: true,
          trailing: status == 'requested'
              ? FilledButton(
                  onPressed: () => _declare(context, d.id),
                  child: Text(tr('J\'ai payé')),
                )
              : Chip(label: Text(isLate ? tr('En retard') : commissionStatusLabel(status))),
        ),
      ),
    );
  }

  Future<void> _declare(BuildContext context, String id) async {
    final method = TextEditingController();
    final reference = TextEditingController();
    final note = TextEditingController();
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: tr('Déclarer le paiement'),
        submitLabel: tr('Déclarer'),
        fieldsBuilder: (_) => [
          Text(tr('L\'éditeur confirmera la réception du paiement.')),
          requiredField(method, tr('Moyen (virement, Orange Money…)'), optional: true),
          requiredField(reference, tr('Référence du paiement'), minLength: 3),
          requiredField(note, tr('Commentaire (facultatif)'), optional: true),
        ],
        onSubmit: () => Api.instance.declareRemittancePayment({
          'remittanceId': id,
          if (method.text.trim().isNotEmpty) 'method': method.text.trim(),
          'reference': reference.text.trim(),
          if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
        }),
      ),
    );
    if (r != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Paiement déclaré. Merci !'))));
    }
  }
}
