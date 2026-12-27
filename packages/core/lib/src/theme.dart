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
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Colors.white),
    // Cibles tactiles larges : plus faciles à toucher pour tout le monde.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 52)),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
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
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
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
