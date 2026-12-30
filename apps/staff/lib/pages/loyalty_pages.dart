import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import '../widgets/form_dialog.dart';

/// Fidélité dans le back-office : clients (comptes créés depuis le menu
/// QR code), coupons de réduction et réglages du parrainage.
/// Lecture : direction et gérants ; actions : administrateur et propriétaire.

int _int(Object? v) => v is num ? v.toInt() : 0;

String _couponValue(Map<String, dynamic> c, String currency) => c['type'] == 'percent'
    ? '-${c['value']} %'
    : '-${formatMoney(_int(c['value']), currency)}';

/// Devise de l'entreprise (pour afficher les montants).
Widget _withCurrency(DocumentReference<Map<String, dynamic>> company, Widget Function(String) builder) {
  return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
    stream: company.snapshots(),
    builder: (context, s) => builder('${s.data?.data()?['currency'] ?? ''}'),
  );
}

// ---------------------------------------------------------------------------
// Clients
// ---------------------------------------------------------------------------
class CustomersTab extends StatefulWidget {
  const CustomersTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  State<CustomersTab> createState() => _CustomersTabState();
}

class _CustomersTabState extends State<CustomersTab> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    return _withCurrency(widget.company, (currency) {
      return Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: tr('Rechercher (nom, e-mail, téléphone, code)'),
            ),
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
          ),
        ),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: widget.company
                .collection('customers')
                .orderBy('createdAt', descending: true)
                .limit(500)
                .snapshots(),
            builder: (context, snap) {
              if (snap.hasError) return Center(child: Text(tr('Erreur : {0}', [snap.error])));
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final all = snap.data!.docs;
              final names = {for (final d in all) d.id: '${d.data()['displayName'] ?? ''}'};
              final docs = all.where((d) {
                if (_search.isEmpty) return true;
                final c = d.data();
                return [c['displayName'], c['email'], c['phone'], c['emailMasked'], c['phoneMasked'], c['referralCode']]
                    .whereType<String>()
                    .any((v) => v.toLowerCase().contains(_search));
              }).toList();
              if (docs.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      all.isEmpty
                          ? tr('Aucun client pour le moment. Les clients créent leur compte depuis le menu QR code.')
                          : tr('Aucun client ne correspond à la recherche.'),
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              }
              return ListView(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(tr('{0} client(s)', [all.length])),
                  ),
                  for (final d in docs) _tile(context, d, names, currency),
                ],
              );
            },
          ),
        ),
      ]);
    });
  }

  Widget _tile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d, Map<String, String> names,
      String currency) {
    final c = d.data();
    final blocked = c['status'] == 'blocked';
    final sponsor = c['referredBy'] == null ? null : names['${c['referredBy']}'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: FramedCard(
        borderWidth: 3,
        padding: EdgeInsets.zero,
        child: ListTile(
          leading: CircleAvatar(child: Icon(blocked ? Icons.block : Icons.person)),
          title: Text('${c['displayName'] ?? ''}'),
          subtitle: Text([
            // Coordonnées chiffrées : version masquée (« Voir les coordonnées » pour le détail).
            [c['email'] ?? c['emailMasked'], c['phone'] ?? c['phoneMasked']].whereType<String>().join(' · '),
            tr('{0} commande(s) payée(s) · {1} dépensés', [_int(c['ordersCount']), formatMoney(_int(c['totalSpent']), currency)]),
            tr('Code de parrainage : {0}', [c['referralCode'] ?? '']) +
                (c['referredBy'] != null ? ' · ${tr('Parrainé par {0}', [sponsor ?? '—'])}' : ''),
            if (blocked && c['statusReason'] != null) tr('Motif : {0}', [c['statusReason']]),
          ].where((s) => s.isNotEmpty).join('\n')),
          isThreeLine: true,
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            if (blocked) Chip(label: Text(tr('Avantages suspendus'))),
            if (widget.session.canManageCompany)
              PopupMenuButton<String>(
                tooltip: tr('Actions'),
                onSelected: (action) => _act(context, action, d.id, '${c['displayName'] ?? ''}', currency),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'contact',
                    child: ListTile(leading: const Icon(Icons.lock_open), title: Text(tr('Voir les coordonnées'))),
                  ),
                  PopupMenuItem(
                    value: 'gift',
                    child: ListTile(leading: const Icon(Icons.card_giftcard), title: Text(tr('Offrir un coupon'))),
                  ),
                  PopupMenuItem(
                    value: blocked ? 'unblock' : 'block',
                    child: ListTile(
                      leading: Icon(blocked ? Icons.check_circle : Icons.block),
                      title: Text(blocked ? tr('Rétablir les avantages') : tr('Suspendre les avantages')),
                    ),
                  ),
                ],
              ),
          ]),
        ),
      ),
    );
  }

  Future<void> _act(BuildContext context, String action, String uid, String name, String currency) async {
    final messenger = ScaffoldMessenger.of(context);
    if (action == 'contact') {
      try {
        final r = await Api.instance.revealCustomerContact(companyId: widget.session.companyId!, customerUid: uid);
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(name),
            content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText(tr('E-mail : {0}', [r['email'] ?? '—'])),
              SelectableText(tr('Téléphone : {0}', [r['phone'] ?? '—'])),
              const SizedBox(height: 8),
              Text(tr('Consultation enregistrée dans le journal de sécurité.'),
                  style: Theme.of(dialogContext).textTheme.bodySmall),
            ]),
            actions: [TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Fermer')))],
          ),
        );
      } on ApiException catch (e) {
        messenger.showSnackBar(SnackBar(content: Text(e.toString())));
      }
      return;
    }
    if (action == 'gift') {
      final r = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (_) => CouponDialog(
          companyId: widget.session.companyId!,
          currency: currency,
          customerUid: uid,
          customerName: name,
        ),
      );
      if (r != null) {
        messenger.showSnackBar(SnackBar(content: Text(tr('Coupon {0} offert à {1}.', [r['code'], name]))));
      }
      return;
    }
    final reason = TextEditingController();
    final block = action == 'block';
    final r = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => FormDialog(
        title: block ? tr('Suspendre les avantages') : tr('Rétablir les avantages'),
        submitLabel: block ? tr('Suspendre') : tr('Rétablir'),
        fieldsBuilder: (_) => [
          Text(block
              ? tr('{0} ne pourra plus utiliser de coupon ni parrainer. Il peut toujours commander.', [name])
              : tr('{0} retrouve ses coupons et son parrainage.', [name])),
          const SizedBox(height: 8),
          requiredField(reason, tr('Motif (gardé dans le journal d\'audit)'), minLength: 3),
        ],
        onSubmit: () => Api.instance.setCustomerStatus(
          companyId: widget.session.companyId!,
          customerUid: uid,
          status: block ? 'blocked' : 'active',
          reason: reason.text.trim(),
        ),
      ),
    );
    if (r != null) {
      messenger.showSnackBar(SnackBar(content: Text(block ? tr('Avantages suspendus.') : tr('Avantages rétablis.'))));
    }
  }
}

// ---------------------------------------------------------------------------
// Coupons et parrainage
// ---------------------------------------------------------------------------
class CouponsTab extends StatelessWidget {
  const CouponsTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  Widget build(BuildContext context) {
    final canEdit = session.canManageCompany;
    return _withCurrency(company, (currency) {
      return Scaffold(
        floatingActionButton: canEdit
            ? FloatingActionButton.extended(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => CouponDialog(companyId: session.companyId!, currency: currency),
                ),
                icon: const Icon(Icons.add),
                label: Text(tr('Nouveau coupon')),
              )
            : null,
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: company.collection('customers').snapshots(),
          builder: (context, customersSnap) {
            final names = {
              for (final d in customersSnap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                d.id: '${d.data()['displayName'] ?? ''}',
            };
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: company.collection('coupons').orderBy('createdAt', descending: true).limit(300).snapshots(),
              builder: (context, snap) {
                if (snap.hasError) return Center(child: Text(tr('Erreur : {0}', [snap.error])));
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final docs = snap.data!.docs;
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  children: [
                    _ReferralSettingsCard(session: session, company: company, currency: currency),
                    const SizedBox(height: 16),
                    Text(tr('Coupons'), style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    if (docs.isEmpty) Text(tr('Aucun coupon. Créez un code à partager (ex. RAMADAN10) ou offrez un coupon à un client depuis l\'onglet Clients.')),
                    for (final d in docs) _couponTile(context, d, names, currency, canEdit),
                  ],
                );
              },
            );
          },
        ),
      );
    });
  }

  Widget _couponTile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d,
      Map<String, String> names, String currency, bool canEdit) {
    final c = d.data();
    final active = c['active'] == true;
    final source = switch ('${c['source']}') {
      'referral_welcome' => tr('Bienvenue parrainage'),
      'referral_reward' => tr('Récompense parrainage'),
      'gift' => tr('Offert'),
      _ => tr('Code public'),
    };
    final limit = c['usageLimit'] == null ? '∞' : '${c['usageLimit']}';
    return Opacity(
      opacity: active ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FramedCard(
          borderWidth: 3,
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.local_offer, color: RestoColors.promo, size: 32),
            title: Row(children: [
              SelectableText('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 2)),
              const SizedBox(width: 8),
              Text(_couponValue(c, currency)),
              IconButton(
                tooltip: tr('Copier'),
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () => Clipboard.setData(ClipboardData(text: '${c['code']}')),
              ),
            ]),
            subtitle: Text([
              [source, if (c['label'] != null) couponLabel('${c['label']}')].join(' · '),
              if (c['customerUid'] != null) tr('Réservé à {0}', [names['${c['customerUid']}'] ?? '—']),
              [
                tr('Utilisé {0} / {1}', [_int(c['usedCount']), limit]),
                if (c['minOrder'] != null) tr('Dès {0} de commande', [formatMoney(_int(c['minOrder']), currency)]),
                if (c['maxDiscount'] != null) tr('Plafond {0}', [formatMoney(_int(c['maxDiscount']), currency)]),
                if (c['validFrom'] != null || c['validUntil'] != null)
                  tr('Du {0} au {1}', [c['validFrom'] ?? '…', c['validUntil'] ?? '…']),
              ].join(' · '),
            ].join('\n')),
            isThreeLine: true,
            trailing: canEdit
                ? IconButton(
                    tooltip: tr('Modifier'),
                    icon: const Icon(Icons.edit),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => CouponDialog(
                        companyId: session.companyId!,
                        currency: currency,
                        existing: d,
                        customerName: c['customerUid'] == null ? null : names['${c['customerUid']}'],
                      ),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _ReferralSettingsCard extends StatelessWidget {
  const _ReferralSettingsCard({required this.session, required this.company, required this.currency});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;
  final String currency;

  String _reward(Object? r) {
    if (r is! Map) return '—';
    return _couponValue(Map<String, dynamic>.from(r), currency);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: company.collection('settings').doc('loyalty').snapshots(),
      builder: (context, snap) {
        final s = snap.data?.data() ?? const <String, dynamic>{};
        final enabled = s['referralEnabled'] == true;
        return FramedCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.diversity_3, color: RestoColors.green),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('Parrainage'), style: Theme.of(context).textTheme.titleLarge)),
              Chip(label: Text(enabled ? tr('Actif') : tr('Désactivé'))),
              if (session.canManageCompany)
                IconButton(
                  tooltip: tr('Modifier'),
                  icon: const Icon(Icons.edit),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _LoyaltySettingsDialog(companyId: session.companyId!, current: s, currency: currency),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            Text(enabled
                ? tr('Le filleul reçoit {0} sur sa première commande ; le parrain reçoit {1} quand elle est payée (dès {2}). Coupons valables {3} jours.', [
                    _reward(s['refereeReward']),
                    _reward(s['referrerReward']),
                    formatMoney(_int(s['rewardMinOrder']), currency),
                    _int(s['rewardValidityDays']),
                  ])
                : tr('Activez le parrainage pour que vos clients invitent leurs proches avec leur code personnel.')),
          ]),
        );
      },
    );
  }
}

/// Récompense : type (pourcentage ou montant) et valeur.
class _RewardEditor extends StatelessWidget {
  const _RewardEditor({required this.label, required this.type, required this.value, required this.onType, required this.currency});
  final String label;
  final String type;
  final TextEditingController value;
  final ValueChanged<String> onType;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Row(children: [
        SegmentedButton<String>(
          segments: [
            const ButtonSegment(value: 'percent', label: Text('%')),
            ButtonSegment(value: 'fixed', label: Text(currency.isEmpty ? tr('Montant') : currency)),
          ],
          selected: {type},
          onSelectionChanged: (s) => onType(s.first),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            controller: value,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(labelText: tr('Valeur')),
            validator: (v) {
              final n = int.tryParse(v ?? '') ?? 0;
              if (n < 1) return tr('Champ obligatoire');
              if (type == 'percent' && n > 100) return tr('Pourcentage entre 1 et 100');
              return null;
            },
          ),
        ),
      ]),
    ]);
  }
}

class _LoyaltySettingsDialog extends StatefulWidget {
  const _LoyaltySettingsDialog({required this.companyId, required this.current, required this.currency});
  final String companyId;
  final Map<String, dynamic> current;
  final String currency;

  @override
  State<_LoyaltySettingsDialog> createState() => _LoyaltySettingsDialogState();
}

class _LoyaltySettingsDialogState extends State<_LoyaltySettingsDialog> {
  late bool _enabled = widget.current['referralEnabled'] == true;
  late String _refereeType = '${(widget.current['refereeReward'] as Map?)?['type'] ?? 'percent'}';
  late String _referrerType = '${(widget.current['referrerReward'] as Map?)?['type'] ?? 'percent'}';
  late final _refereeValue =
      TextEditingController(text: '${(widget.current['refereeReward'] as Map?)?['value'] ?? 10}');
  late final _referrerValue =
      TextEditingController(text: '${(widget.current['referrerReward'] as Map?)?['value'] ?? 10}');
  late final _minOrder = TextEditingController(text: '${widget.current['rewardMinOrder'] ?? 0}');
  late final _days = TextEditingController(text: '${widget.current['rewardValidityDays'] ?? 60}');

  @override
  void dispose() {
    for (final c in [_refereeValue, _referrerValue, _minOrder, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: tr('Réglages du parrainage'),
      submitLabel: tr('Enregistrer'),
      fieldsBuilder: (_) => [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Parrainage actif')),
          value: _enabled,
          onChanged: (v) => setState(() => _enabled = v),
        ),
        _RewardEditor(
          label: tr('Coupon de bienvenue du filleul (1re commande)'),
          type: _refereeType,
          value: _refereeValue,
          currency: widget.currency,
          onType: (t) => setState(() => _refereeType = t),
        ),
        const SizedBox(height: 12),
        _RewardEditor(
          label: tr('Coupon du parrain (quand la 1re commande du filleul est payée)'),
          type: _referrerType,
          value: _referrerValue,
          currency: widget.currency,
          onType: (t) => setState(() => _referrerType = t),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _minOrder,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: tr('Montant minimum de la 1re commande du filleul ({0})', [widget.currency]),
          ),
        ),
        TextFormField(
          controller: _days,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: tr('Validité des coupons de parrainage (jours)')),
          validator: (v) {
            final n = int.tryParse(v ?? '') ?? 0;
            return n < 1 || n > 365 ? tr('Entre 1 et 365 jours') : null;
          },
        ),
      ],
      onSubmit: () => Api.instance.saveLoyaltySettings({
        'companyId': widget.companyId,
        'referralEnabled': _enabled,
        'refereeReward': {'type': _refereeType, 'value': int.parse(_refereeValue.text)},
        'referrerReward': {'type': _referrerType, 'value': int.parse(_referrerValue.text)},
        'rewardMinOrder': int.tryParse(_minOrder.text) ?? 0,
        'rewardValidityDays': int.tryParse(_days.text) ?? 60,
      }),
    );
  }
}

/// Création ou modification d'un coupon. Avec [customerUid] : coupon offert
/// à ce client (réservé) ; sinon code public à partager.
class CouponDialog extends StatefulWidget {
  const CouponDialog({
    super.key,
    required this.companyId,
    required this.currency,
    this.existing,
    this.customerUid,
    this.customerName,
  });
  final String companyId;
  final String currency;
  final DocumentSnapshot<Map<String, dynamic>>? existing;
  final String? customerUid;
  final String? customerName;

  @override
  State<CouponDialog> createState() => _CouponDialogState();
}

class _CouponDialogState extends State<CouponDialog> {
  late final Map<String, dynamic> _c = widget.existing?.data() ?? const {};
  late final _code = TextEditingController(text: '${_c['code'] ?? ''}');
  late final _label = TextEditingController(text: '${_c['label'] ?? ''}');
  late String _type = '${_c['type'] ?? 'percent'}';
  late final _value = TextEditingController(text: _c['value'] == null ? '' : '${_c['value']}');
  late final _minOrder = TextEditingController(text: _c['minOrder'] == null ? '' : '${_c['minOrder']}');
  late final _maxDiscount = TextEditingController(text: _c['maxDiscount'] == null ? '' : '${_c['maxDiscount']}');
  late final _usageLimit = TextEditingController(
      text: _c['usageLimit'] == null ? (widget.customerUid != null ? '1' : '') : '${_c['usageLimit']}');
  late final _perCustomer = TextEditingController(text: '${_c['perCustomerLimit'] ?? 1}');
  late String? _from = _c['validFrom'] as String?;
  late String? _until = _c['validUntil'] as String?;
  late bool _active = _c['active'] as bool? ?? true;

  bool get _editing => widget.existing != null;

  @override
  void dispose() {
    for (final c in [_code, _label, _value, _minOrder, _maxDiscount, _usageLimit, _perCustomer]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _pick(bool from) async {
    final now = DateTime.now();
    final current = DateTime.tryParse((from ? _from : _until) ?? '') ?? now;
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      initialDate: current,
    );
    if (picked == null) return;
    setState(() {
      if (from) {
        _from = _key(picked);
      } else {
        _until = _key(picked);
      }
    });
  }

  Widget _number(TextEditingController c, String label, {bool required = false, String? helper}) {
    return TextFormField(
      controller: c,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, helperText: helper),
      validator: required
          ? (v) {
              final n = int.tryParse(v ?? '') ?? 0;
              if (n < 1) return tr('Champ obligatoire');
              if (_type == 'percent' && n > 100) return tr('Pourcentage entre 1 et 100');
              return null;
            }
          : null,
    );
  }

  int? _opt(TextEditingController c) {
    final n = int.tryParse(c.text.trim());
    return n == null || n <= 0 ? null : n;
  }

  @override
  Widget build(BuildContext context) {
    final reserved = widget.customerUid ?? _c['customerUid'] as String?;
    return FormDialog(
      title: _editing
          ? tr('Modifier le coupon {0}', [_c['code']])
          : reserved != null
              ? tr('Offrir un coupon à {0}', [widget.customerName ?? ''])
              : tr('Nouveau coupon'),
      submitLabel: tr('Enregistrer'),
      fieldsBuilder: (_) => [
        if (!_editing)
          TextFormField(
            controller: _code,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: tr('Code (facultatif)'),
              helperText: tr('Ex. RAMADAN10. Laissez vide pour un code créé automatiquement.'),
            ),
            validator: (v) {
              final t = (v ?? '').trim().toUpperCase();
              if (t.isEmpty) return null;
              return RegExp(r'^[A-Z0-9-]{3,24}$').hasMatch(t)
                  ? null
                  : tr('Code invalide (3 à 24 lettres, chiffres ou tirets)');
            },
          ),
        TextFormField(
          controller: _label,
          decoration: InputDecoration(labelText: tr('Libellé affiché au client (facultatif)')),
        ),
        const SizedBox(height: 12),
        Row(children: [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'percent', label: Text(tr('Pourcentage'))),
              ButtonSegment(value: 'fixed', label: Text(tr('Montant fixe'))),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _number(_value, _type == 'percent' ? tr('Réduction (%)') : tr('Réduction ({0})', [widget.currency]),
                required: true),
          ),
        ]),
        _number(_minOrder, tr('Commande minimum ({0}, facultatif)', [widget.currency])),
        if (_type == 'percent')
          _number(_maxDiscount, tr('Réduction maximum ({0}, facultatif)', [widget.currency])),
        _number(_usageLimit, tr('Nombre total d\'utilisations (vide = illimité)')),
        _number(_perCustomer, tr('Utilisations par client'), helper: tr('0 = illimité')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(tr('Période :')),
          OutlinedButton(
            onPressed: () => _pick(true),
            child: Text(_from == null ? tr('Dès maintenant') : tr('Du {0}', [_from])),
          ),
          OutlinedButton(
            onPressed: () => _pick(false),
            child: Text(_until == null ? tr('Sans fin') : tr('Au {0}', [_until])),
          ),
          if (_from != null || _until != null)
            TextButton(
              onPressed: () => setState(() {
                _from = null;
                _until = null;
              }),
              child: Text(tr('Sans limite de dates')),
            ),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Coupon actif')),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
      ],
      onSubmit: () {
        if (_from != null && _until != null && _from!.compareTo(_until!) > 0) {
          throw ApiException(tr('La date de fin doit suivre la date de début.'));
        }
        return Api.instance.saveCoupon({
          'companyId': widget.companyId,
          if (_editing) 'couponId': widget.existing!.id,
          if (!_editing && _code.text.trim().isNotEmpty) 'code': _code.text.trim().toUpperCase(),
          if (_label.text.trim().isNotEmpty) 'label': _label.text.trim(),
          'type': _type,
          'value': int.parse(_value.text),
          if (_opt(_minOrder) != null) 'minOrder': _opt(_minOrder),
          if (_type == 'percent' && _opt(_maxDiscount) != null) 'maxDiscount': _opt(_maxDiscount),
          if (_from != null) 'validFrom': _from,
          if (_until != null) 'validUntil': _until,
          if (_opt(_usageLimit) != null) 'usageLimit': _opt(_usageLimit),
          'perCustomerLimit': int.tryParse(_perCustomer.text) ?? 1,
          if (!_editing && widget.customerUid != null) 'customerUid': widget.customerUid,
          'active': _active,
        });
      },
    );
  }
}
