import 'package:material_ui/material_ui.dart';

import 'translations.dart';

/// Langues proposées dans les applications.
const List<String> supportedLanguages = ['fr', 'en', 'es', 'pt'];

/// Nom de chaque langue, écrit dans cette langue (pour le sélecteur).
const Map<String, String> languageNames = {
  'fr': 'Français',
  'en': 'English',
  'es': 'Español',
  'pt': 'Português',
};

/// Langue active. Changer sa valeur redessine toute l'application.
final ValueNotifier<String> appLanguage = ValueNotifier<String>('fr');

/// Choisit la langue de départ : celle mémorisée, sinon celle du navigateur,
/// sinon le français.
String pickLanguage({String? saved, String? browser}) {
  if (saved != null && supportedLanguages.contains(saved)) return saved;
  final prefix = (browser ?? '').toLowerCase().split(RegExp('[-_]')).first;
  return supportedLanguages.contains(prefix) ? prefix : 'fr';
}

/// Traduit un texte écrit en français (la langue de référence du code).
/// Les valeurs variables sont notées {0}, {1}… dans le texte.
/// Un texte sans traduction s'affiche en français plutôt que de disparaître.
String tr(String french, [List<Object?> args = const []]) {
  final lang = appLanguage.value;
  var text = lang == 'fr' ? french : (translations[lang]?[french] ?? french);
  for (var i = 0; i < args.length; i++) {
    text = text.replaceAll('{$i}', '${args[i] ?? ''}');
  }
  return text;
}

/// Texte d'un contenu saisi par le restaurant (nom d'un plat, catégorie…) :
/// la traduction saisie pour la langue active, sinon le texte d'origine.
String localizedField(Map<String, dynamic>? doc, String field) {
  final base = '${doc?[field] ?? ''}';
  final lang = appLanguage.value;
  final all = doc?['translations'];
  if (all is Map) {
    final forLang = all[lang];
    if (forLang is Map) {
      final value = forLang[field];
      if (value is String && value.trim().isNotEmpty) return value;
    }
  }
  return base;
}

/// Redessine toute l'application quand la langue change, sans rien perdre :
/// le panier, la commande suivie et l'onglet ouvert restent en place.
class LanguageScope extends StatefulWidget {
  const LanguageScope({super.key, required this.child});
  final Widget child;

  @override
  State<LanguageScope> createState() => _LanguageScopeState();
}

class _LanguageScopeState extends State<LanguageScope> {
  @override
  void initState() {
    super.initState();
    appLanguage.addListener(_onChange);
  }

  @override
  void dispose() {
    appLanguage.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (!mounted) return;
    void rebuild(Element element) {
      element.markNeedsBuild();
      element.visitChildren(rebuild);
    }

    (context as Element).visitChildren(rebuild);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Bouton de choix de la langue (à placer dans une barre d'application).
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: tr('Langue'),
      icon: const Icon(Icons.translate),
      initialValue: appLanguage.value,
      onSelected: (lang) => appLanguage.value = lang,
      itemBuilder: (context) => [
        for (final code in supportedLanguages)
          PopupMenuItem(
            value: code,
            child: Row(children: [
              SizedBox(
                width: 28,
                child: code == appLanguage.value ? const Icon(Icons.check, size: 18) : null,
              ),
              Text(languageNames[code]!),
            ]),
          ),
      ],
    );
  }
}
