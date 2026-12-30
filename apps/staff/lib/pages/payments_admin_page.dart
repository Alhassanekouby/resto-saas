import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';

/// Super administrateur : raccordements des prestataires de paiement
/// (agrégateurs mobile money et cartes, par pays) et sécurité des données.
class PaymentsAdminTab extends StatefulWidget {
  const PaymentsAdminTab({super.key});

  @override
  State<PaymentsAdminTab> createState() => _PaymentsAdminTabState();
}

class _PaymentsAdminTabState extends State<PaymentsAdminTab> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _saving = false;
  bool _encrypting = false;
  final Map<String, Map<String, dynamic>> _edits = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.instance.paymentProvidersStatus();
      if (!mounted) return;
      setState(() {
        _data = r;
        _error = null;
        _edits.clear();
        for (final p in (r['providers'] as List? ?? const [])) {
          final m = Map<String, dynamic>.from(p as Map);
          _edits['${m['id']}'] = {'enabled': m['enabled'] == true, 'mode': '${m['mode'] ?? 'sandbox'}'};
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Api.instance.savePaymentProviders(_edits);
      messenger.showSnackBar(SnackBar(content: Text(tr('Réglages des paiements enregistrés.'))));
      await _load();
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _encryptExisting() async {
    setState(() => _encrypting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await Api.instance.encryptExistingData();
      messenger.showSnackBar(SnackBar(
        content: Text(tr('{0} fiche(s) client chiffrée(s).', [r['customers'] ?? 0])),
      ));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _encrypting = false);
    }
  }

  String _statusLabel(String s) => switch (s) {
        'active_ready' => tr('Raccordé'),
        'awaiting_integration' => tr('Accès présents : raccordement à finaliser'),
        _ => tr('Accès à fournir'),
      };

  Color _statusColor(String s) => switch (s) {
        'active_ready' => RestoColors.green,
        'awaiting_integration' => RestoColors.blue,
        _ => RestoColors.yellowDark,
      };

  String _country(String code) {
    final c = countryByCode(code);
    return c == null ? code : '${c.flag} ${c.name}';
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return Center(child: Text(_error!));
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    final theme = Theme.of(context);
    final providers = [for (final p in (data['providers'] as List? ?? const [])) Map<String, dynamic>.from(p as Map)];
    final countries = [for (final c in (data['countries'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)]
      ..sort((a, b) => _country('${a['country']}').compareTo(_country('${b['country']}')));

    return ListView(padding: const EdgeInsets.all(16), children: [
      FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Prestataires de paiement'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(tr('Mobile money et cartes bancaires par agrégateur. Un prestataire est utilisé quand il est raccordé (accès déposés dans Secret Manager et connexion finalisée) ET activé ici. Les cartes sont saisies sur la page sécurisée du prestataire : aucune donnée de carte n\'est stockée.')),
          if (data['simulated'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('Émulateurs : tous les moyens sont simulés.'), style: TextStyle(color: RestoColors.blue)),
            ),
          const SizedBox(height: 12),
          for (final p in providers) _provider(context, p),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save),
            label: Text(tr('Enregistrer')),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Moyens de paiement par pays'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(columns: [
              DataColumn(label: Text(tr('Pays'))),
              DataColumn(label: Text(tr('Proposés (agrégateurs)'))),
              DataColumn(label: Text(tr('Actifs'))),
            ], rows: [
              for (final c in countries)
                DataRow(cells: [
                  DataCell(Text(_country('${c['country']}'))),
                  DataCell(Text([for (final m in (c['methods'] as List? ?? const [])) paymentMethodLabel('$m')].join(', ')
                      .ifEmpty(tr('Aucun agrégateur : raccordement direct à prévoir')))),
                  DataCell(Text([for (final m in (c['active'] as List? ?? const [])) paymentMethodLabel('$m')].join(', ')
                      .ifEmpty('—'))),
                ]),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Sécurité des données'), style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final line in [
            tr('Toutes les données : chiffrées sur disque (AES-256, Google Cloud) et sur le réseau (TLS 1.2+, HTTPS obligatoire).'),
            tr('Données sensibles chiffrées en plus par la plateforme (AES-256-GCM, clé dans Secret Manager) : messages du tchat, e-mail et téléphone des clients, numéros mobile money, réponses des prestataires de paiement.'),
            tr('Cartes bancaires : saisies uniquement chez le prestataire certifié PCI DSS, jamais enregistrées.'),
            tr('Accès contrôlés par rôle et par établissement (règles Firestore et Storage) ; consultations des coordonnées journalisées.'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Icon(Icons.lock_outline, size: 18, color: RestoColors.green),
                const SizedBox(width: 8),
                Expanded(child: Text(line)),
              ]),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _encrypting ? null : _encryptExisting,
            icon: _encrypting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.enhanced_encryption),
            label: Text(tr('Chiffrer les données déjà enregistrées')),
          ),
        ]),
      ),
    ]);
  }

  Widget _provider(BuildContext context, Map<String, dynamic> p) {
    final id = '${p['id']}';
    final edit = _edits[id] ?? {'enabled': false, 'mode': 'sandbox'};
    final status = '${p['status']}';
    final creds = [for (final c in (p['credentials'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.account_balance, color: RestoColors.green),
            const SizedBox(width: 8),
            Expanded(child: Text('${p['name']}', style: Theme.of(context).textTheme.titleMedium)),
            Chip(
              label: Text(_statusLabel(status), style: TextStyle(color: _statusColor(status))),
              side: BorderSide(color: _statusColor(status)),
              backgroundColor: Colors.white,
            ),
          ]),
          Text(tr('Pays : {0}', [[for (final c in (p['countries'] as List? ?? const [])) _country('$c')].join(', ')])),
          const SizedBox(height: 4),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in creds)
              Chip(
                avatar: Icon(c['present'] == true ? Icons.check_circle : Icons.cancel,
                    size: 18, color: c['present'] == true ? RestoColors.green : Colors.red.shade700),
                label: Text('${c['name']}'),
                visualDensity: VisualDensity.compact,
              ),
          ]),
          Row(children: [
            Switch(
              value: edit['enabled'] == true,
              onChanged: (v) => setState(() => _edits[id] = {...edit, 'enabled': v}),
            ),
            Text(tr('Activé')),
            const SizedBox(width: 24),
            DropdownButton<String>(
              value: '${edit['mode']}',
              items: [
                DropdownMenuItem(value: 'sandbox', child: Text(tr('Test (bac à sable)'))),
                DropdownMenuItem(value: 'live', child: Text(tr('Production'))),
              ],
              onChanged: (v) => setState(() => _edits[id] = {...edit, 'mode': v ?? 'sandbox'}),
            ),
          ]),
        ]),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
