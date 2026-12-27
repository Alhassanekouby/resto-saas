import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'form_dialog.dart';

/// Fiche publique d'un établissement : adresse, ville, téléphone, position
/// GPS (galaxie partenaire, carte) et pourboires proposés sur l'addition.
class RestaurantInfoDialog extends StatefulWidget {
  const RestaurantInfoDialog({super.key, required this.restaurant});
  final DocumentSnapshot<Map<String, dynamic>> restaurant;

  @override
  State<RestaurantInfoDialog> createState() => _RestaurantInfoDialogState();
}

class _RestaurantInfoDialogState extends State<RestaurantInfoDialog> {
  late final Map<String, dynamic> _r = widget.restaurant.data() ?? const {};
  late final _address = TextEditingController(text: '${_r['address'] ?? ''}');
  late final _city = TextEditingController(text: '${_r['city'] ?? ''}');
  late final _phone = TextEditingController(text: '${_r['phone'] ?? ''}');
  late final _gps = TextEditingController(
      text: _r['gps'] is Map ? '${(_r['gps'] as Map)['lat']}, ${(_r['gps'] as Map)['lng']}' : '');
  late bool _tips = _r['tipsEnabled'] != false;
  late final _percents = TextEditingController(
      text: ((_r['tipPercents'] as List?) ?? const [5, 10, 15]).join(', '));

  @override
  void dispose() {
    for (final c in [_address, _city, _phone, _gps, _percents]) {
      c.dispose();
    }
    super.dispose();
  }

  /// « 9.5091, -13.7122 » (copié depuis Google Maps) → {lat, lng}.
  static Map<String, double>? parseGps(String text) {
    final parts = text.split(RegExp(r'[,;\s]+')).where((p) => p.isNotEmpty).toList();
    if (parts.length != 2) return null;
    final lat = double.tryParse(parts[0]);
    final lng = double.tryParse(parts[1]);
    if (lat == null || lng == null || lat.abs() > 90 || lng.abs() > 180) return null;
    return {'lat': lat, 'lng': lng};
  }

  static List<int>? parsePercents(String text) {
    final list = text.split(RegExp(r'[,;\s%]+')).where((p) => p.isNotEmpty).map(int.tryParse).toList();
    if (list.any((p) => p == null || p < 1 || p > 50) || list.length > 4) return null;
    return list.cast<int>();
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      title: tr('Fiche de l\'établissement'),
      submitLabel: tr('Enregistrer'),
      fieldsBuilder: (_) => [
        requiredField(_address, tr('Adresse'), minLength: 5),
        requiredField(_city, tr('Ville'), minLength: 2),
        requiredField(_phone, tr('Téléphone'), minLength: 6, keyboardType: TextInputType.phone),
        TextFormField(
          controller: _gps,
          decoration: InputDecoration(
            labelText: tr('Position GPS (facultatif)'),
            hintText: '9.5091, -13.7122',
            helperText: tr('Dans Google Maps : clic droit sur le restaurant, puis cliquez sur les coordonnées pour les copier.'),
            helperMaxLines: 3,
          ),
          validator: (v) => (v ?? '').trim().isEmpty || parseGps(v!) != null
              ? null
              : tr('Format attendu : latitude, longitude'),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Proposer un pourboire sur l\'addition')),
          value: _tips,
          onChanged: (v) => setState(() => _tips = v),
        ),
        if (_tips)
          TextFormField(
            controller: _percents,
            decoration: InputDecoration(
              labelText: tr('Pourcentages suggérés'),
              helperText: tr('Jusqu\'à 4 valeurs entre 1 et 50, ex. 5, 10, 15'),
            ),
            validator: (v) => parsePercents(v ?? '') != null && parsePercents(v ?? '')!.isNotEmpty
                ? null
                : tr('Jusqu\'à 4 valeurs entre 1 et 50, ex. 5, 10, 15'),
          ),
      ],
      onSubmit: () async {
        await widget.restaurant.reference.update({
          'address': _address.text.trim(),
          'city': _city.text.trim(),
          'phone': _phone.text.trim(),
          'gps': _gps.text.trim().isEmpty ? null : parseGps(_gps.text),
          'tipsEnabled': _tips,
          if (_tips) 'tipPercents': parsePercents(_percents.text),
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': FirebaseAuth.instance.currentUser!.uid,
        });
        return <String, dynamic>{};
      },
    );
  }
}
