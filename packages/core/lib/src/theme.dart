import 'package:material_ui/material_ui.dart';

import 'i18n.dart';

/// Couleurs de la marque, choisies pour rester lisibles par tous :
/// texte foncé sur cartes blanches (contraste supérieur à 7:1),
/// fond doux vert et bleu, cadres jaunes épais bien visibles.
class RestoColors {
  static const Color green = Color(0xFF0B6E4F);
  static const Color blue = Color(0xFF1565C0);
  static const Color yellow = Color(0xFFF5B800);

  /// Jaune foncé pour les textes sur fond clair (contraste suffisant).
  static const Color yellowDark = Color(0xFF8A5A00);
  static const Color backgroundGreen = Color(0xFFDDF3E6);
  static const Color backgroundBlue = Color(0xFFDCEAFB);
  static const Color ink = Color(0xFF14211B);
  static const Color promo = Color(0xFFC62828);

  /// Contours des colonnes de la caisse.
  static const Color red = Color(0xFFC62828);
  static const Color black = Color(0xFF1B1B1B);

  /// Couleurs complémentaires des rubriques (assez foncées pour un texte blanc).
  static const Color orange = Color(0xFFD35400);
  static const Color purple = Color(0xFF6A1B9A);
  static const Color teal = Color(0xFF00796B);
  static const Color indigo = Color(0xFF283593);
  static const Color brown = Color(0xFF6D4C41);
}

/// Thème commun aux applications (back-office, menu client, borne).
ThemeData restoTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: RestoColors.green,
    primary: RestoColors.green,
    secondary: RestoColors.blue,
    tertiary: RestoColors.yellow,
    surface: Colors.white,
  );
  return ThemeData(
    colorScheme: scheme,
    // Le fond dégradé est dessiné par RestoBackground, derrière chaque écran.
    scaffoldBackgroundColor: Colors.transparent,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: RestoColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    // Encadrés : cartes blanches cerclées de jaune, fenêtres cerclées de bleu.
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: RestoColors.yellow, width: 2.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: RestoColors.blue, width: 3),
      ),
    ),
    dividerTheme: const DividerThemeData(color: RestoColors.backgroundBlue, thickness: 1.5),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: RestoColors.backgroundGreen,
      side: const BorderSide(color: RestoColors.yellow, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
    // Cibles tactiles larges : plus faciles à toucher pour tout le monde.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: RestoColors.green, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: RestoColors.blue, width: 2.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: RestoColors.red, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: RestoColors.red, width: 2.5),
      ),
    ),
    visualDensity: VisualDensity.standard,
  );
}

/// Fond dégradé vert et bleu, doux pour garder les textes lisibles.
class RestoBackground extends StatelessWidget {
  const RestoBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [RestoColors.backgroundGreen, RestoColors.backgroundBlue],
        ),
      ),
      child: child,
    );
  }
}

/// Aperçu encadré : carte blanche avec un contour jaune épais.
class FramedCard extends StatelessWidget {
  const FramedCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderWidth = 4,
    this.padding = const EdgeInsets.all(12),
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(18);
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      child: Material(
        color: Colors.white,
        elevation: 2,
        shadowColor: Colors.black26,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: RestoColors.yellow, width: borderWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: Container(
          // Filet bleu intérieur sous le contour jaune.
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: RestoColors.blue.withValues(alpha: 0.35), width: 1.5),
          ),
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Encadré épais à deux couleurs : contour extérieur jaune, contour
/// intérieur à la couleur choisie (bleu, vert, rouge, noir…), fond blanc,
/// avec un bandeau de titre facultatif.
class DoubleFrame extends StatelessWidget {
  const DoubleFrame({
    super.key,
    required this.child,
    this.inner = RestoColors.blue,
    this.outer = RestoColors.yellow,
    this.title,
    this.icon,
    this.trailing,
    this.outerWidth = 5,
    this.innerWidth = 3,
    this.padding = EdgeInsets.zero,
    this.expand = false,
  });

  /// Vrai quand l'encadré occupe toute la hauteur disponible (colonne,
  /// écran) : son contenu prend alors la place restante sous le titre.
  final bool expand;

  final Widget child;
  final Color inner;
  final Color outer;
  final String? title;
  final IconData? icon;
  final Widget? trailing;
  final double outerWidth;
  final double innerWidth;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final head = title;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: outer, width: outerWidth),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: inner, width: innerWidth),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (head != null)
              Container(
                color: inner,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(children: [
                  if (icon != null) ...[Icon(icon, color: Colors.white), const SizedBox(width: 8)],
                  Expanded(
                    child: Text(
                      head,
                      style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                  if (trailing != null) trailing!,
                ]),
              ),
            if (expand)
              Expanded(child: Padding(padding: padding, child: child))
            else
              Padding(padding: padding, child: child),
          ],
        ),
      ),
    );
  }
}

/// Rubrique d'un espace : encadré jaune + couleur de la rubrique, avec son
/// titre, qui occupe toute la hauteur de l'onglet.
class SectionFrame extends StatelessWidget {
  const SectionFrame({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
  });
  final String title;
  final IconData icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: DoubleFrame(
        inner: color,
        title: title,
        icon: icon,
        expand: true,
        outerWidth: 4,
        innerWidth: 2.5,
        child: ColoredBox(color: color.withValues(alpha: 0.04), child: child),
      ),
    );
  }
}

/// Indicateur chiffré d'un tableau de bord : encadré jaune + couleur.
class ColorKpi extends StatelessWidget {
  const ColorKpi({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.note,
    this.width = 230,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final String? note;
  final double width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: width,
      child: DoubleFrame(
        inner: color,
        outerWidth: 4,
        innerWidth: 2.5,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            ]),
            const SizedBox(height: 8),
            Text(value,
                style: theme.textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.bold)),
            if (note != null) ...[
              const SizedBox(height: 4),
              Text(note!, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

/// Photo d'un produit, avec une image de remplacement si elle manque.
class ProductPhoto extends StatelessWidget {
  const ProductPhoto({super.key, required this.url, this.height = 140, this.semanticLabel});
  final String? url;
  final double height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      height: height,
      color: RestoColors.backgroundGreen,
      alignment: Alignment.center,
      child: const Icon(Icons.restaurant, size: 48, color: RestoColors.green),
    );
    final link = url;
    if (link == null || link.isEmpty) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        link,
        height: height,
        width: double.infinity,
        fit: BoxFit.cover,
        semanticLabel: semanticLabel,
        // Dans le navigateur, affiche l'image même sans réglage CORS du stockage.
        webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
        errorBuilder: (context, error, stackTrace) => placeholder,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : SizedBox(height: height, child: const Center(child: CircularProgressIndicator())),
      ),
    );
  }
}

/// Étiquette « promotion » bien visible (rouge sur blanc, texte en clair).
class PromoBadge extends StatelessWidget {
  const PromoBadge({super.key, required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: RestoColors.promo,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
      ),
    );
  }
}

/// Pourcentage de réduction arrondi, pour l'étiquette (ex. « -20 % »).
String discountLabel(int price, int promoPrice) {
  if (price <= 0 || promoPrice >= price) return tr('Promo');
  final percent = ((price - promoPrice) * 100 / price).round();
  return '-$percent %';
}
