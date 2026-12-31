import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'i18n.dart';
import 'money.dart';
import 'order_api.dart' show functionsRegion;
import 'payment_methods.dart';
import 'theme.dart';

/// Paiement en ligne d'une commande par le client : mobile money ou carte
/// bancaire, selon les moyens disponibles (et activés) dans le pays du
/// restaurant. La carte est saisie sur la page sécurisée du prestataire :
/// aucun numéro de carte ne passe par la plateforme.

Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
  final r = await FirebaseFunctions.instanceFor(region: functionsRegion)
      .httpsCallable(name)
      .call(<String, dynamic>{...data, 'lang': appLanguage.value});
  return Map<String, dynamic>.from(r.data as Map);
}

String _newKey() {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  return 'online_${now}_${(now.hashCode & 0xffffff).toRadixString(36)}'.padRight(20, '0');
}

class OnlinePaymentSection extends StatefulWidget {
  const OnlinePaymentSection({super.key, required this.orderRef, required this.order});
  final DocumentReference<Map<String, dynamic>> orderRef;
  final Map<String, dynamic> order;

  @override
  State<OnlinePaymentSection> createState() => _OnlinePaymentSectionState();
}

class _OnlinePaymentSectionState extends State<OnlinePaymentSection> {
  late final Map<String, String> _ids = {
    'companyId': widget.orderRef.parent.parent!.parent.parent!.id,
    'restaurantId': widget.orderRef.parent.parent!.id,
  };
  late final Future<Map<String, dynamic>> _options = _call('paymentOptions', _ids);
  String? _busy;
  String? _message;
  String? _checkoutUrl;
  String? _pendingPaymentId;
  bool _simulated = false;

  bool get _payable {
    final o = widget.order;
    return o['customerUid'] != null &&
        o['status'] != 'cancelled' &&
        o['paymentStatus'] != 'paid' &&
        o['paymentStatus'] != 'refunded' &&
        o['paymentStatus'] != 'partially_refunded';
  }

  Future<void> _pay(Map<String, dynamic> method) async {
    String? phone;
    if (method['kind'] == 'mobile') {
      phone = await _askPhone(method);
      if (phone == null) return;
    }
    setState(() {
      _busy = '${method['id']}';
      _message = null;
      _checkoutUrl = null;
    });
    try {
      final r = await _call('initiateOnlinePayment', {
        ..._ids,
        'orderId': widget.orderRef.id,
        'method': method['id'],
        if (phone != null) 'phone': phone,
        'idempotencyKey': _newKey(),
      });
      final url = r['checkoutUrl'] as String?;
      setState(() {
        _pendingPaymentId = '${r['paymentId']}';
        _simulated = r['simulated'] == true;
        _checkoutUrl = url;
        _message = (r['instructions'] as String?) ??
            (method['kind'] == 'card'
                ? tr('Terminez le paiement sur la page sécurisée.')
                : tr('Validez le paiement sur votre téléphone.'));
      });
      if (url != null) openExternalUrl?.call(url);
    } on FirebaseFunctionsException catch (e) {
      setState(() => _message = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _simulate(String outcome) async {
    try {
      await _call('simulateMobilePayment', {..._ids, 'paymentId': _pendingPaymentId, 'outcome': outcome});
      setState(() {
        _message = outcome == 'succeeded' ? tr('Paiement confirmé (simulation).') : tr('Paiement refusé (simulation).');
        _pendingPaymentId = null;
      });
    } on FirebaseFunctionsException catch (e) {
      setState(() => _message = e.message ?? e.code);
    }
  }

  /// Paiement direct (compte du restaurant) : statut demandé à l'opérateur.
  Future<void> _check() async {
    try {
      final r = await _call('checkPaymentStatus', {..._ids, 'paymentId': _pendingPaymentId});
      setState(() {
        final status = '${r['status']}';
        _message = status == 'succeeded'
            ? tr('Paiement confirmé. Merci !')
            : status == 'failed'
                ? tr('Paiement refusé ou annulé.')
                : tr('Paiement pas encore confirmé. Réessayez dans un instant.');
        if (status != 'pending') _pendingPaymentId = null;
      });
    } on FirebaseFunctionsException catch (e) {
      setState(() => _message = e.message ?? e.code);
    }
  }

  Future<String?> _askPhone(Map<String, dynamic> method) async {
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final r = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr('Payer avec {0}', [paymentMethodLabel('${method['id']}')])),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: tr('Votre numéro {0}', [paymentMethodLabel('${method['id']}')])),
            validator: (v) => RegExp(r'^\+?\d{8,15}$').hasMatch((v ?? '').replaceAll(RegExp(r'[\s.-]'), ''))
                ? null
                : tr('Numéro invalide'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: Text(tr('Annuler'))),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.of(dialogContext).pop(controller.text.trim());
            },
            child: Text(tr('Payer')),
          ),
        ],
      ),
    );
    return r;
  }

  @override
  Widget build(BuildContext context) {
    if (!_payable) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: _options,
      builder: (context, snap) {
        final methods = [
          for (final m in (snap.data?['methods'] as List? ?? const []))
            if ((m as Map)['active'] == true) Map<String, dynamic>.from(m),
        ];
        if (methods.isEmpty) return const SizedBox.shrink();
        final currency = '${widget.order['currency'] ?? ''}';
        final due = ((widget.order['total'] as num?) ?? 0).toInt() +
            ((widget.order['platformFee'] as num?) ?? 0).toInt() -
            ((widget.order['paidAmount'] as num?) ?? 0).toInt() -
            ((widget.order['platformFeePaid'] as num?) ?? 0).toInt();
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: RestoColors.yellow, width: 3),
              borderRadius: BorderRadius.circular(16),
              color: Colors.white,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('Payer en ligne'), style: theme.textTheme.titleLarge),
              if (due > 0) Text(tr('Montant à payer : {0}', [formatMoney(due, currency)])),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in methods)
                  FilledButton.tonalIcon(
                    onPressed: _busy == null ? () => _pay(m) : null,
                    icon: _busy == m['id']
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(paymentMethodIcon('${m['id']}')),
                    label: Text(paymentMethodLabel('${m['id']}')),
                  ),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.lock_outline, size: 16),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(tr('Paiement sécurisé : vos données de carte ne sont jamais enregistrées.'),
                      style: theme.textTheme.bodySmall),
                ),
              ]),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(_message!),
              ],
              if (_checkoutUrl != null) ...[
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(child: SelectableText(_checkoutUrl!, style: theme.textTheme.bodySmall)),
                  IconButton(
                    tooltip: tr('Copier le lien'),
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () => Clipboard.setData(ClipboardData(text: _checkoutUrl!)),
                  ),
                ]),
              ],
              if (!_simulated && _pendingPaymentId != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _check,
                    icon: const Icon(Icons.refresh),
                    label: Text(tr('J\'ai payé : vérifier mon paiement')),
                  ),
                ),
              // Émulateurs : le client joue le rôle du prestataire.
              if (_simulated && _pendingPaymentId != null)
                Wrap(spacing: 8, children: [
                  TextButton(onPressed: () => _simulate('succeeded'), child: Text(tr('Simuler : validé'))),
                  TextButton(onPressed: () => _simulate('failed'), child: Text(tr('Simuler : refusé'))),
                ]),
            ]),
          ),
        );
      },
    );
  }
}
