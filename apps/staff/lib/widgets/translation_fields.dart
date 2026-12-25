import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// Contenu du menu multilingue : traductions saisies par le restaurant.
/// Le texte principal (nom, description) reste celui saisi au-dessus ;
/// ces champs sont facultatifs. Un champ vide = texte principal affiché.
class TranslationControllers {
  TranslationControllers(Object? initial, this.fields) {
    final all = initial is Map ? initial : const {};
    for (final lang in otherLanguages) {
      final forLang = all[lang] is Map ? all[lang] as Map : const {};
      _controllers[lang] = {
        for (final f in fields) f: TextEditingController(text: '${forLang[f] ?? ''}'),
      };
    }
  }

  /// Langues à traduire (le texte principal est saisi en français).
  static const List<String> otherLanguages = ['en', 'es', 'pt'];

  final List<String> fields;
  final Map<String, Map<String, TextEditingController>> _controllers = {};

  /// Valeur à enregistrer dans Firestore (`translations`).
  Map<String, dynamic> toMap() {
    final out = <String, dynamic>{};
    for (final lang in otherLanguages) {
      final values = <String, String>{};
      for (final f in fields) {
        final v = _controllers[lang]![f]!.text.trim();
        if (v.isNotEmpty) values[f] = v;
      }
      if (values.isNotEmpty) out[lang] = values;
    }
    return out;
  }

  void dispose() {
    for (final m in _controllers.values) {
      for (final c in m.values) {
        c.dispose();
      }
    }
  }

  String _label(String field, String lang) {
    final language = languageNames[lang]!;
    return switch (field) {
      'name' => tr('Nom en {0}', [language]),
      'description' => tr('Description en {0}', [language]),
      _ => '$field ($language)',
    };
  }

  /// Bloc repliable à placer dans un formulaire.
  Widget build() {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.translate),
      title: Text(tr('Traductions (anglais, espagnol, portugais)')),
      subtitle: Text(tr('Facultatif : sans traduction, le texte principal est affiché.')),
      children: [
        for (final lang in otherLanguages)
          for (final f in fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextFormField(
                controller: _controllers[lang]![f],
                decoration: InputDecoration(labelText: _label(f, lang)),
                maxLength: f == 'name' ? 120 : 500,
                maxLines: f == 'description' ? 2 : 1,
              ),
            ),
      ],
    );
  }
}
