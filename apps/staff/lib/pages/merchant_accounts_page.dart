import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';

/// Back-office : chaque établissement raccorde SES comptes Orange Money,
/// Wave ou MTN MoMo. Les paiements des clients arrivent alors directement
/// sur ces comptes. Les clés sont chiffrées et jamais réaffichées.
class MerchantAccountsTab extends StatefulWidget {
  const MerchantAccountsTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  State<MerchantAccountsTab> createState() => _MerchantAccountsTabState();
}

class _MerchantAccountsTabState extends State<MerchantAccountsTab> {
  String? _restaurantId;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: widget.session,
      company: widget.company,
      builder: (context, restaurants) {
        if (restaurants.isEmpty) return Center(child: Text(tr('Aucun établissement accessible.')));
        final selected = restaurants.firstWhere((r) => r.id == _restaurantId, orElse: () => restaurants.first);
        return ListView(padding: const EdgeInsets.all(16), children: [
          FramedCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Encaissement en ligne'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(tr('Raccordez les comptes marchands de l\'établissement : les paiements mobile money des clients arrivent directement sur ces comptes. Les clés sont chiffrées et ne sont jamais réaffichées.')),
              if (restaurants.length > 1) ...[
                const SizedBox(height: 8),
                DropdownButton<String>(
                  value: selected.id,
                  items: [
                    for (final r in restaurants)
                      DropdownMenuItem(value: r.id, child: Text('${r.data()?['name'] ?? r.id}')),
                  ],
                  onChanged: (v) => setState(() => _restaurantId = v),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 12),
          _RestaurantAccounts(
            key: ValueKey(selected.id),
            companyId: widget.session.companyId!,
            restaurantId: selected.id,
          ),
        ]);
      },
    );
  }
}

class _RestaurantAccounts extends StatefulWidget {
  const _RestaurantAccounts({super.key, required this.companyId, required this.restaurantId});
  final String companyId;
  final String restaurantId;

  @override
  State<_RestaurantAccounts> createState() => _RestaurantAccountsState();
}

class _RestaurantAccountsState extends State<_RestaurantAccounts> {
  late Future<Map<String, dynamic>> _data = _load();
  String? _busy;

  Map<String, dynamic> get _ids => {'companyId': widget.companyId, 'restaurantId': widget.restaurantId};

  Future<Map<String, dynamic>> _load() => Api.instance.listMerchantAccounts(_ids);

  void _reload() => setState(() => _data = _load());

  Future<void> _run(String key, Future<Map<String, dynamic>> Function() action, {String? done}) async {
    setState(() => _busy = key);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await action();
      messenger.showSnackBar(SnackBar(content: Text('${r['message'] ?? done ?? tr('Enregistré.')}')));
      _reload();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _data,
      builder: (context, s) {
        if (s.hasError) return Text('${s.error}');
        if (!s.hasData) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
        final providers = [for (final p in (s.data!['providers'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
        final country = countryByCode(s.data!['country'] as String?);
        if (providers.isEmpty) {
          return Text(tr('Aucun opérateur raccordable en direct dans ce pays ({0}). Les paiements passeront par les agrégateurs de la plateforme.',
              [country?.name ?? '—']));
        }
        return Column(children: [for (final p in providers) _card(context, p)]);
      },
    );
  }

  (String, Color) _status(Map<String, dynamic>? a) {
    if (a == null) return (tr('Non raccordé'), Colors.grey);
    if (a['enabled'] == false) return (tr('Désactivé'), Colors.grey);
    final mode = a['mode'] == 'live' ? tr('production') : tr('test');
    return switch (a['status']) {
      'connected' => (tr('Raccordé ({0})', [mode]), RestoColors.green),
      'error' => (tr('Erreur de connexion'), Colors.red.shade700),
      _ => (tr('À tester'), RestoColors.yellowDark),
    };
  }

  Widget _card(BuildContext context, Map<String, dynamic> p) {
    final id = '${p['id']}';
    final a = p['account'] == null ? null : Map<String, dynamic>.from(p['account'] as Map);
    final (label, color) = _status(a);
    final masked = a == null ? const <String, dynamic>{} : Map<String, dynamic>.from(a['masked'] as Map? ?? const {});
    final fields = [for (final f in (p['fields'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
    final lastTest = a?['lastTest'] is Map ? Map<String, dynamic>.from(a!['lastTest'] as Map) : null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: RestoColors.yellow, width: 3),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(paymentMethodIcon(id), color: RestoColors.green, size: 32),
            const SizedBox(width: 12),
            Expanded(child: Text('${p['name']}', style: Theme.of(context).textTheme.titleLarge)),
            Chip(
              label: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
              side: BorderSide(color: color),
              backgroundColor: Colors.white,
            ),
          ]),
          if (a != null) ...[
            const SizedBox(height: 8),
            for (final f in fields)
              if ('${masked[f['key']] ?? ''}'.isNotEmpty) Text('${f['label']} : ${masked[f['key']]}'),
            if (lastTest != null)
              Text(tr('Dernier test : {0}', ['${lastTest['message'] ?? ''}']),
                  style: TextStyle(color: lastTest['ok'] == true ? RestoColors.green : Colors.red.shade700)),
          ],
          const SizedBox(height: 8),
          Text(tr('Accès : {0}', ['${p['portal']}']), style: Theme.of(context).textTheme.bodySmall),
          if (id == 'wave')
            Row(children: [
              Expanded(
                child: Text(tr('Adresse du webhook à déclarer chez Wave : {0}', ['${p['webhookUrl']}']),
                    style: Theme.of(context).textTheme.bodySmall),
              ),
              IconButton(
                tooltip: tr('Copier'),
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () => Clipboard.setData(ClipboardData(text: '${p['webhookUrl']}')),
              ),
            ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            FilledButton.icon(
              onPressed: _busy != null ? null : () => _edit(context, p, a),
              icon: Icon(a == null ? Icons.link : Icons.edit),
              label: Text(a == null ? tr('Raccorder') : tr('Modifier')),
            ),
            if (a != null) ...[
              OutlinedButton.icon(
                onPressed: _busy != null
                    ? null
                    : () => _run('test-$id', () => Api.instance.testMerchantAccount({..._ids, 'provider': id})),
                icon: _busy == 'test-$id'
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.network_check),
                label: Text(tr('Tester la connexion')),
              ),
              TextButton.icon(
                onPressed: _busy != null ? null : () => _disconnect(context, id, '${p['name']}'),
                icon: const Icon(Icons.link_off),
                label: Text(tr('Déconnecter')),
              ),
            ],
          ]),
        ]),
      ),
    );
  }

  Future<void> _disconnect(BuildContext context, String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Déconnecter {0} ?', [name])),
        content: Text(tr('Les clés seront effacées. Les clients ne pourront plus payer avec ce compte.')),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: Text(tr('Annuler'))),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: Text(tr('Déconnecter'))),
        ],
      ),
    );
    if (ok != true) return;
    await _run('delete-$id', () => Api.instance.deleteMerchantAccount({..._ids, 'provider': id}), done: tr('Compte déconnecté.'));
  }

  Future<void> _edit(BuildContext context, Map<String, dynamic> p, Map<String, dynamic>? a) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _AccountDialog(ids: _ids, provider: p, account: a),
    );
    if (saved == true) _reload();
  }
}

class _AccountDialog extends StatefulWidget {
  const _AccountDialog({required this.ids, required this.provider, required this.account});
  final Map<String, dynamic> ids;
  final Map<String, dynamic> provider;
  final Map<String, dynamic>? account;

  @override
  State<_AccountDialog> createState() => _AccountDialogState();
}

class _AccountDialogState extends State<_AccountDialog> {
  final _form = GlobalKey<FormState>();
  late final List<Map<String, dynamic>> _fields = [
    for (final f in (widget.provider['fields'] as List? ?? const [])) Map<String, dynamic>.from(f as Map),
  ];
  late final Map<String, TextEditingController> _controllers = {
    for (final f in _fields)
      '${f['key']}': TextEditingController(
          // Valeurs non secrètes pré-remplies ; les secrets restent vides (inchangés si vides).
          text: f['secret'] == true ? '' : '${(widget.account?['masked'] as Map?)?[f['key']] ?? ''}'),
  };
  late String _mode = '${widget.account?['mode'] ?? 'sandbox'}';
  late bool _enabled = widget.account?['enabled'] != false;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.saveMerchantAccount({
        ...widget.ids,
        'provider': widget.provider['id'],
        'mode': _mode,
        'enabled': _enabled,
        'fields': {for (final e in _controllers.entries) e.key: e.value.text.trim()},
      });
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.account != null;
    return AlertDialog(
      title: Text(tr('Compte {0}', ['${widget.provider['name']}'])),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'sandbox', label: Text(tr('Test'))),
                  ButtonSegment(value: 'live', label: Text(tr('Production'))),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              for (final f in _fields)
                TextFormField(
                  controller: _controllers['${f['key']}'],
                  obscureText: f['secret'] == true,
                  decoration: InputDecoration(
                    labelText: '${f['label']}',
                    helperText: f['secret'] == true && existing
                        ? tr('Laisser vide pour garder la valeur enregistrée')
                        : '${f['help'] ?? ''}',
                  ),
                  validator: (v) => (f['required'] == true && (v ?? '').trim().isEmpty && !(f['secret'] == true && existing))
                      ? tr('Obligatoire')
                      : null,
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _enabled,
                onChanged: (v) => setState(() => _enabled = v),
                title: Text(tr('Proposer ce moyen de paiement aux clients')),
              ),
              Text(tr('Après l\'enregistrement, cliquez sur « Tester la connexion » : le compte n\'est utilisé qu\'une fois le test réussi.'),
                  style: Theme.of(context).textTheme.bodySmall),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ]),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr('Annuler'))),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Enregistrer'))),
      ],
    );
  }
}
