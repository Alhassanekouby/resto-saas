import 'package:material_ui/material_ui.dart';

import 'countries.dart';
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

/// Drapeau affiché pour chaque langue.
const Map<String, String> languageFlags = {
  'fr': '🇫🇷',
  'en': '🇬🇧',
  'es': '🇪🇸',
  'pt': '🇵🇹',
};

/// Langue active. Changer sa valeur redessine toute l'application.
final ValueNotifier<String> appLanguage = ValueNotifier<String>('fr');

/// Mémorisation sur l'appareil, branchée par chaque application
/// (localStorage du navigateur).
class LanguagePrefs {
  static String? Function(String key)? read;
  static void Function(String key, String value)? write;

  static const _choiceKey = 'resto.lang';
  static const _answeredKey = 'resto.langAsked';

  /// Langue choisie explicitement par l'utilisateur, s'il y en a une.
  static String? get savedChoice {
    final v = read?.call(_choiceKey);
    return supportedLanguages.contains(v) ? v : null;
  }

  /// Vrai quand la question « quelle langue ? » a déjà eu une réponse.
  static bool get answered => savedChoice != null || read?.call(_answeredKey) == '1';
}

/// Langue de départ : le choix mémorisé, sinon la langue officielle du pays,
/// sinon celle du navigateur, sinon le français.
String pickLanguage({String? saved, String? country, String? browser}) {
  if (saved != null && supportedLanguages.contains(saved)) return saved;
  final fromCountry = countryByCode(country) ?? countryFromLocale(browser);
  if (fromCountry != null) return fromCountry.language;
  final prefix = (browser ?? '').toLowerCase().split(RegExp('[-_]')).first;
  return supportedLanguages.contains(prefix) ? prefix : 'fr';
}

/// L'utilisateur choisit une langue : elle est appliquée et mémorisée.
void chooseLanguage(String lang, {bool remember = true}) {
  if (!supportedLanguages.contains(lang)) return;
  if (remember) LanguagePrefs.write?.call(LanguagePrefs._choiceKey, lang);
  appLanguage.value = lang;
}

/// L'utilisateur passe la question : on garde la langue du pays.
void skipLanguageChoice() {
  LanguagePrefs.write?.call(LanguagePrefs._answeredKey, '1');
}

/// Pays connu (entreprise, établissement) : sa langue officielle s'applique,
/// sauf si l'utilisateur a choisi lui-même une langue.
void applyCountryLanguage(String? countryCode) {
  if (LanguagePrefs.savedChoice != null || countryByCode(countryCode) == null) return;
  appLanguage.value = officialLanguageOf(countryCode);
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

/// Bouton de choix de la langue : drapeau de la langue active.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key, this.remember = true});

  /// Faux sur une borne : le choix d'un client n'est pas gardé pour le suivant.
  final bool remember;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: tr('Langue'),
      initialValue: appLanguage.value,
      onSelected: (lang) => chooseLanguage(lang, remember: remember),
      itemBuilder: (context) => [
        for (final code in supportedLanguages)
          PopupMenuItem(
            value: code,
            child: Row(children: [
              Text(languageFlags[code]!, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 12),
              Expanded(child: Text(languageNames[code]!)),
              if (code == appLanguage.value) const Icon(Icons.check, size: 18),
            ]),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(languageFlags[appLanguage.value]!, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 6),
          Text(appLanguage.value.toUpperCase()),
          const Icon(Icons.arrow_drop_down),
        ]),
      ),
    );
  }
}

/// Écran de démarrage : choix de la langue, avec le drapeau de chaque langue.
/// « Passer » garde la langue officielle du pays.
class LanguagePickerPage extends StatelessWidget {
  const LanguagePickerPage({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(Icons.translate, size: 48),
                const SizedBox(height: 12),
                // Affiché dans les 4 langues : l'utilisateur n'a encore rien choisi.
                Text('Choisissez votre langue', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text('Choose your language · Elija su idioma · Escolha o seu idioma',
                    textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 24),
                for (final code in supportedLanguages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
                        side: BorderSide(
                          color: code == appLanguage.value
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline,
                          width: code == appLanguage.value ? 2 : 1,
                        ),
                      ),
                      onPressed: () {
                        chooseLanguage(code);
                        onDone();
                      },
                      child: Row(children: [
                        Text(languageFlags[code]!, style: const TextStyle(fontSize: 32)),
                        const SizedBox(width: 16),
                        Expanded(child: Text(languageNames[code]!, style: theme.textTheme.titleLarge)),
                        if (code == appLanguage.value) Icon(Icons.check_circle, color: theme.colorScheme.primary),
                      ]),
                    ),
                  ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    skipLanguageChoice();
                    onDone();
                  },
                  child: Text(tr('Passer : garder la langue du pays ({0})',
                      ['${languageFlags[appLanguage.value]} ${languageNames[appLanguage.value]}'])),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Affiche l'écran de choix de la langue au premier lancement, puis l'application.
class LanguageGate extends StatefulWidget {
  const LanguageGate({super.key, required this.child});
  final Widget child;

  @override
  State<LanguageGate> createState() => _LanguageGateState();
}

class _LanguageGateState extends State<LanguageGate> {
  late bool _answered = LanguagePrefs.answered;

  @override
  Widget build(BuildContext context) {
    if (_answered) return widget.child;
    return LanguagePickerPage(onDone: () => setState(() => _answered = true));
  }
}
