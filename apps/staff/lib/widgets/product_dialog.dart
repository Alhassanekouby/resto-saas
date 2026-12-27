import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/api.dart';
import '../services/session.dart';
import 'form_dialog.dart';
import 'translation_fields.dart';

/// Ouvre le formulaire de création ou de modification d'un produit.
Future<void> showProductDialog(
  BuildContext context, {
  required DocumentSnapshot<Map<String, dynamic>> restaurant,
  required String categoryId,
  required Session session,
  QueryDocumentSnapshot<Map<String, dynamic>>? existing,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _ProductDialog(
      restaurant: restaurant,
      categoryId: categoryId,
      session: session,
      existing: existing,
    ),
  );
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({
    required this.restaurant,
    required this.categoryId,
    required this.session,
    this.existing,
  });

  final DocumentSnapshot<Map<String, dynamic>> restaurant;
  final String categoryId;
  final Session session;
  final QueryDocumentSnapshot<Map<String, dynamic>>? existing;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  late final Map<String, dynamic> _initial = widget.existing?.data() ?? {};
  late final _name = TextEditingController(text: _initial['name'] as String?);
  late final _description =
      TextEditingController(text: _initial['description'] as String?);
  late final _translations =
      TranslationControllers(_initial['translations'], const ['name', 'description']);
  late final _price = TextEditingController(
      text: _initial['price'] != null ? '${_initial['price']}' : '');
  late final _promo = TextEditingController(
      text: _initial['promoPrice'] != null ? '${_initial['promoPrice']}' : '');
  late final _promoLabel = TextEditingController(text: _initial['promoLabel'] as String?);
  late String? _promoFrom = _initial['promoFrom'] as String?;
  late String? _promoUntil = _initial['promoUntil'] as String?;

  /// Référence du produit, connue dès l'ouverture (même pour un nouveau
  /// produit) : la photo est rangée sous cet identifiant.
  late final DocumentReference<Map<String, dynamic>> _ref =
      widget.existing?.reference ?? widget.restaurant.reference.collection('products').doc();
  late String? _imageUrl = _initial['imageUrl'] as String?;
  late String? _imagePath = _initial['imagePath'] as String?;
  bool _uploading = false;
  String? _photoError;

  late final _prep = TextEditingController(
      text: _initial['prepMinutes'] != null ? '${_initial['prepMinutes']}' : '');

  late String _vatRateCode = (_initial['vatRateCode'] as String?) ??
      (widget.restaurant.data()?['defaultVatRateCode'] as String?) ??
      'normal';
  late String? _station = _initial['station'] as String?;
  late final Set<String> _allergens = {
    ...((_initial['allergens'] as List?) ?? const []).whereType<String>()
  };
  late bool _available = _initial['available'] != false;
  late bool _active = _initial['status'] != 'inactive';
  late final List<OptionGroup> _groups = [
    for (final g in (_initial['optionGroups'] as List? ?? const []))
      if (g is Map) OptionGroup.fromMap(Map<String, dynamic>.from(g)),
  ];

  String get _currency => '${widget.restaurant.data()?['currency'] ?? ''}';

  List<Map<String, dynamic>> get _vatRates => [
        for (final r in (widget.restaurant.data()?['vatRates'] as List? ?? const []))
          if (r is Map) Map<String, dynamic>.from(r),
      ];

  Future<Map<String, dynamic>> _save() async {
    final price = parseMoney(_price.text);
    if (price == null) throw ApiException(tr('Prix invalide.'));
    final promo = _promo.text.trim().isEmpty ? null : parseMoney(_promo.text);
    if (_promo.text.trim().isNotEmpty && promo == null) {
      throw ApiException(tr('Prix promotionnel invalide.'));
    }
    if (promo != null && promo >= price) {
      throw ApiException(tr('Le prix promotionnel doit être inférieur au prix normal.'));
    }
    if (_promoFrom != null && _promoUntil != null && _promoFrom!.compareTo(_promoUntil!) > 0) {
      throw ApiException(tr('La date de fin de l\'offre doit suivre la date de début.'));
    }
    if (_uploading) throw ApiException(tr('Patientez : la photo est en cours d\'envoi.'));
    final prep = _prep.text.trim().isEmpty ? null : int.tryParse(_prep.text.trim());
    if (_prep.text.trim().isNotEmpty && (prep == null || prep < 0 || prep > 240)) {
      throw ApiException(tr('Temps de préparation : entre 0 et 240 minutes.'));
    }
    for (final g in _groups) {
      final error = g.validate();
      if (error != null) throw ApiException(error);
    }

    final uid = widget.session.user.uid;
    final data = <String, dynamic>{
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'translations': _translations.toMap(),
      'categoryId': widget.categoryId,
      'price': price,
      'promoPrice': promo,
      'promoLabel': promo == null || _promoLabel.text.trim().isEmpty ? null : _promoLabel.text.trim(),
      'promoFrom': promo == null ? null : _promoFrom,
      'promoUntil': promo == null ? null : _promoUntil,
      'imageUrl': _imageUrl,
      'imagePath': _imagePath,
      'vatRateCode': _vatRateCode,
      'prepMinutes': prep,
      'station': _station,
      'allergens': _allergens.toList()..sort(),
      'available': _available,
      'status': _active ? 'active' : 'inactive',
      'optionGroups': [for (final g in _groups) g.toMap()],
      'companyId': widget.session.companyId,
      'restaurantId': widget.restaurant.id,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': uid,
    };

    final existing = widget.existing;
    if (existing != null) {
      await existing.reference.update(data);
      return {'id': existing.id};
    }
    final ref = _ref;
    await ref.set({
      ...data,
      'id': ref.id,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': uid,
    });
    return {'id': ref.id};
  }

  /// Photo du produit : choisie dans la galerie (ou l'appareil photo sur
  /// téléphone), réduite à 1200 px et compressée avant l'envoi.
  Future<void> _pickPhoto() async {
    setState(() => _photoError = null);
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 80,
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    final name = file.name.toLowerCase();
    final contentType = file.mimeType ??
        (name.endsWith('.png')
            ? 'image/png'
            : name.endsWith('.webp')
                ? 'image/webp'
                : 'image/jpeg');
    if (!const ['image/jpeg', 'image/png', 'image/webp'].contains(contentType)) {
      setState(() => _photoError = tr('Format accepté : JPEG, PNG ou WebP.'));
      return;
    }
    if (bytes.length >= 2 * 1024 * 1024) {
      setState(() => _photoError = tr('Photo trop lourde (2 Mo maximum).'));
      return;
    }
    setState(() => _uploading = true);
    try {
      // Une seule photo par produit : toujours le même fichier, remplacé.
      final path = 'companies/${widget.session.companyId}/restaurants/${widget.restaurant.id}'
          '/products/${_ref.id}/photo';
      final storageRef = FirebaseStorage.instance.ref(path);
      await storageRef.putData(
          bytes, SettableMetadata(contentType: contentType, cacheControl: 'public, max-age=86400'));
      // Le numéro de version force les menus à afficher la nouvelle photo.
      final url = '${await storageRef.getDownloadURL()}&v=${DateTime.now().millisecondsSinceEpoch}';
      final previous = _imagePath;
      setState(() {
        _imageUrl = url;
        _imagePath = path;
      });
      if (previous != null && previous != path) _deleteQuietly(previous);
    } catch (e) {
      setState(() => _photoError = tr('Envoi de la photo impossible : {0}', [e]));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _removePhoto() {
    final previous = _imagePath;
    setState(() {
      _imageUrl = null;
      _imagePath = null;
    });
    if (previous != null) _deleteQuietly(previous);
  }

  /// Suppression de l'ancienne photo : sans gravité si elle échoue.
  void _deleteQuietly(String path) {
    FirebaseStorage.instance.ref(path).delete().catchError((Object _) {});
  }

  Future<void> _pickDate(bool start) async {
    final current = start ? _promoFrom : _promoUntil;
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(current ?? '') ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked == null) return;
    final value = '${picked.year}-${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      if (start) {
        _promoFrom = value;
      } else {
        _promoUntil = value;
      }
    });
  }

  String _dateLabel(String? day) {
    if (day == null) return tr('Sans limite');
    final parts = day.split('-');
    return parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : day;
  }

  Widget _photoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Photo du produit'), style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 6),
        FramedCard(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _uploading
                  ? const SizedBox(height: 160, child: Center(child: CircularProgressIndicator()))
                  : ProductPhoto(url: _imageUrl, height: 160),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.tonalIcon(
                  onPressed: _uploading ? null : _pickPhoto,
                  icon: const Icon(Icons.add_a_photo),
                  label: Text(_imageUrl == null ? tr('Ajouter une photo') : tr('Changer la photo')),
                ),
                if (_imageUrl != null)
                  TextButton.icon(
                    onPressed: _uploading ? null : _removePhoto,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(tr('Retirer la photo')),
                  ),
              ]),
              if (_photoError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_photoError!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              Text(tr('JPEG, PNG ou WebP, 2 Mo maximum. Visible sur les bornes et le menu QR code.'),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }

  Widget _promoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: _promoLabel,
          maxLength: 40,
          decoration: InputDecoration(
            labelText: tr('Libellé de l\'offre (facultatif)'),
            hintText: tr('ex. Offre de la semaine'),
          ),
        ),
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(tr('Période de l\'offre :')),
          OutlinedButton.icon(
            onPressed: () => _pickDate(true),
            icon: const Icon(Icons.event),
            label: Text(tr('Du {0}', [_dateLabel(_promoFrom)])),
          ),
          OutlinedButton.icon(
            onPressed: () => _pickDate(false),
            icon: const Icon(Icons.event),
            label: Text(tr('Au {0}', [_dateLabel(_promoUntil)])),
          ),
          if (_promoFrom != null || _promoUntil != null)
            TextButton(
              onPressed: () => setState(() {
                _promoFrom = null;
                _promoUntil = null;
              }),
              child: Text(tr('Sans limite de dates')),
            ),
        ]),
        Text(tr('Sans prix promo, l\'offre n\'est pas affichée.'),
            style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FormDialog(
      title: widget.existing == null ? tr('Nouveau produit') : tr('Modifier le produit'),
      submitLabel: tr('Enregistrer'),
      onSubmit: _save,
      fieldsBuilder: (_) => [
        _photoSection(),
        const SizedBox(height: 8),
        requiredField(_name, tr('Nom du produit'), minLength: 1),
        TextFormField(
          controller: _description,
          decoration: InputDecoration(labelText: tr('Description')),
          maxLines: 2,
        ),
        _translations.build(),
        Row(children: [
          Expanded(
            child: TextFormField(
              controller: _price,
              decoration: InputDecoration(labelText: tr('Prix de vente TTC ({0})', [_currency])),
              keyboardType: TextInputType.number,
              validator: (v) => parseMoney(v ?? '') == null ? tr('Montant entier attendu') : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _promo,
              decoration: InputDecoration(labelText: tr('Prix promo ({0}, facultatif)', [_currency])),
              keyboardType: TextInputType.number,
            ),
          ),
        ]),
        _promoSection(),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: _vatRates.any((r) => r['code'] == _vatRateCode)
                  ? _vatRateCode
                  : null,
              decoration: const InputDecoration(labelText: 'TVA'),
              items: [
                for (final r in _vatRates)
                  DropdownMenuItem(
                      value: '${r['code']}', child: Text('${r['label']}')),
              ],
              validator: (v) => v == null ? tr('Choisissez un taux') : null,
              onChanged: (v) => setState(() => _vatRateCode = v ?? _vatRateCode),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextFormField(
              controller: _prep,
              decoration: InputDecoration(labelText: tr('Préparation (min)')),
              keyboardType: TextInputType.number,
            ),
          ),
        ]),
        DropdownButtonFormField<String?>(
          initialValue: _station,
          decoration: InputDecoration(labelText: tr('Poste de préparation')),
          items: [
            DropdownMenuItem<String?>(value: null, child: Text(tr('Aucun'))),
            for (final e in stationLabels.entries)
              DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) => setState(() => _station = v),
        ),
        Text(tr('Allergènes'), style: theme.textTheme.titleSmall),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in allergenLabels.entries)
              FilterChip(
                label: Text(e.value),
                selected: _allergens.contains(e.key),
                onSelected: (v) => setState(
                    () => v ? _allergens.add(e.key) : _allergens.remove(e.key)),
              ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Disponible à la commande')),
          subtitle: Text(tr('Désactivez pour suspendre temporairement le plat.')),
          value: _available,
          onChanged: (v) => setState(() => _available = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Produit actif')),
          subtitle: Text(tr('Un produit inactif disparaît du menu sans être supprimé.')),
          value: _active,
          onChanged: (v) => setState(() => _active = v),
        ),
        const Divider(),
        Text(tr('Options (taille, sauces, suppléments…)'), style: theme.textTheme.titleSmall),
        for (final g in _groups) _groupEditor(g),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _groups.add(
                OptionGroup(name: '', options: [OptionChoice(name: '')]))),
            icon: const Icon(Icons.add),
            label: Text(tr('Ajouter un groupe d\'options')),
          ),
        ),
      ],
    );
  }

  Widget _groupEditor(OptionGroup g) {
    return Card(
      key: ObjectKey(g),
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  initialValue: g.name,
                  decoration: InputDecoration(labelText: tr('Nom du groupe (ex. Sauce)')),
                  onChanged: (v) => g.name = v,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: TextFormField(
                  initialValue: '${g.min}',
                  decoration: InputDecoration(labelText: tr('Min')),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => g.min = int.tryParse(v) ?? g.min,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 70,
                child: TextFormField(
                  initialValue: '${g.max}',
                  decoration: InputDecoration(labelText: tr('Max')),
                  keyboardType: TextInputType.number,
                  onChanged: (v) => g.max = int.tryParse(v) ?? g.max,
                ),
              ),
              IconButton(
                tooltip: tr('Supprimer le groupe'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () => setState(() => _groups.remove(g)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(tr('Min 0 = facultatif ; min 1 = choix obligatoire.'),
                style: Theme.of(context).textTheme.bodySmall),
            for (final o in g.options)
              Padding(
                key: ObjectKey(o),
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      initialValue: o.name,
                      decoration: InputDecoration(labelText: tr('Choix')),
                      onChanged: (v) => o.name = v,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextFormField(
                      initialValue: '${o.price}',
                      decoration: InputDecoration(labelText: tr('Supplément ({0})', [_currency])),
                      keyboardType: TextInputType.number,
                      onChanged: (v) => o.price = parseMoney(v) ?? -1,
                    ),
                  ),
                  IconButton(
                    tooltip: tr('Supprimer ce choix'),
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => g.options.remove(o)),
                  ),
                ]),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => g.options.add(OptionChoice(name: ''))),
                icon: const Icon(Icons.add),
                label: Text(tr('Ajouter un choix')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
