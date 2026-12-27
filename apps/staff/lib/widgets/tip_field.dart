import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// Pourboire facultatif : boutons rapides (pourcentages de l'établissement)
/// ou montant libre. Il s'ajoute à l'addition, hors TVA et hors chiffre
/// d'affaires.
class TipField extends StatefulWidget {
  const TipField({
    super.key,
    required this.controller,
    required this.baseAmount,
    required this.currency,
    this.percents = const [5, 10, 15],
    this.onChanged,
  });

  final TextEditingController controller;

  /// Montant sur lequel se calculent les pourcentages (le montant encaissé).
  final int Function() baseAmount;
  final String currency;
  final List<num> percents;
  final VoidCallback? onChanged;

  /// Réglages de pourboire d'un établissement (null : pourboires désactivés).
  static List<num>? percentsOf(Map<String, dynamic>? restaurant) {
    if (restaurant?['tipsEnabled'] == false) return null;
    final list = (restaurant?['tipPercents'] as List?)?.whereType<num>().where((p) => p > 0 && p <= 50).toList();
    return list == null || list.isEmpty ? const [5, 10, 15] : list;
  }

  @override
  State<TipField> createState() => _TipFieldState();
}

class _TipFieldState extends State<TipField> {
  num? _percent;

  void _set(num? percent) {
    setState(() => _percent = percent);
    final tip = percent == null ? 0 : (widget.baseAmount() * percent / 100).round();
    widget.controller.text = tip == 0 ? '' : '$tip';
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SizedBox(height: 8),
      Text(tr('Pourboire (facultatif)'), style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Wrap(spacing: 8, children: [
        ChoiceChip(label: Text(tr('Aucun')), selected: _percent == null && widget.controller.text.isEmpty,
            onSelected: (_) => _set(null)),
        for (final p in widget.percents)
          ChoiceChip(label: Text('$p %'), selected: _percent == p, onSelected: (_) => _set(p)),
      ]),
      TextFormField(
        controller: widget.controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: tr('Montant du pourboire ({0})', [widget.currency])),
        onChanged: (_) {
          setState(() => _percent = null);
          widget.onChanged?.call();
        },
        validator: (v) {
          final tip = int.tryParse((v ?? '').trim()) ?? 0;
          return tip > widget.baseAmount() ? tr('Pourboire trop élevé (maximum : le montant de l\'addition).') : null;
        },
      ),
    ]);
  }
}
