import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// Tableau du menu pour une télévision ou une vitrine (`?mode=menu`) :
/// 3 produits au plus par page, en grand (photo, nom, prix), côte à côte et
/// en plein écran. Les pages défilent toutes seules (diaporama).
/// `&s=12` règle la durée d'une page en secondes (10 par défaut).
class MenuBoardPage extends StatefulWidget {
  const MenuBoardPage({super.key, required this.restaurantRef, this.secondsPerPage = 10});
  final DocumentReference<Map<String, dynamic>> restaurantRef;
  final int secondsPerPage;

  @override
  State<MenuBoardPage> createState() => _MenuBoardPageState();
}

/// Une ligne du tableau : le produit et le nom de sa catégorie.
class _Row {
  _Row(this.product, this.category);
  final MenuProduct product;
  final String category;
}

class _MenuBoardPageState extends State<MenuBoardPage> {
  /// Nombre maximum de produits affichés ensemble.
  static const int _maxPerPage = 3;

  /// Couleur intérieure des cartes, en alternance (contour extérieur jaune).
  static const _frameColors = [RestoColors.blue, RestoColors.green, RestoColors.orange];

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _restaurant =
      widget.restaurantRef.snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _categories = widget.restaurantRef
      .collection('categories')
      .where('active', isEqualTo: true)
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _products = widget.restaurantRef
      .collection('products')
      .where('status', isEqualTo: 'active')
      .snapshots();

  Timer? _timer;
  int _page = 0;
  int _pageCount = 1;

  @override
  void initState() {
    super.initState();
    final seconds = widget.secondsPerPage.clamp(4, 120);
    _timer = Timer.periodic(Duration(seconds: seconds), (_) {
      if (!mounted || _pageCount <= 1) return;
      setState(() => _page = (_page + 1) % _pageCount);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  List<_Row> _rows(
    Map<String, dynamic>? restaurant,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> categoryDocs,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> productDocs,
  ) {
    final categories = [...categoryDocs]..sort((a, b) =>
        ((a.data()['position'] as num?) ?? 0).compareTo((b.data()['position'] as num?) ?? 0));
    final order = <String, int>{for (var i = 0; i < categories.length; i++) categories[i].id: i};
    final names = <String, String>{for (final c in categories) c.id: localizedField(c.data(), 'name')};
    final today = businessDayKey(DateTime.now().toUtc(), countryOfRestaurant(restaurant));
    final rows = [
      for (final p in productDocs)
        if (order.containsKey(p.data()['categoryId']))
          _Row(MenuProduct.fromMap(p.id, p.data(), today: today), names[p.data()['categoryId']] ?? ''),
    ];
    rows.sort((a, b) {
      final byCategory = (order[a.product.categoryId] ?? 0).compareTo(order[b.product.categoryId] ?? 0);
      return byCategory != 0 ? byCategory : a.product.name.compareTo(b.product.name);
    });
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _restaurant,
          builder: (context, rs) {
            final restaurant = rs.data?.data();
            if (rs.hasData && restaurant == null) {
              return Center(child: Text(tr('Ce restaurant est introuvable ou fermé.')));
            }
            final currency = '${restaurant?['currency'] ?? ''}';
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _categories,
              builder: (context, cs) => StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _products,
                builder: (context, ps) {
                  if (cs.hasError || ps.hasError) {
                    return Center(child: Text(tr('Erreur : {0}', [cs.error ?? ps.error])));
                  }
                  if (!cs.hasData || !ps.hasData || !rs.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final rows = _rows(restaurant, cs.data!.docs, ps.data!.docs);
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _title(context, '${restaurant?['name'] ?? ''}'),
                        const SizedBox(height: 12),
                        Expanded(child: _board(context, rows, currency)),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _title(BuildContext context, String name) {
    return Row(children: [
      const Icon(Icons.restaurant_menu, color: RestoColors.green, size: 32),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          name,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: RestoColors.ink,
                fontWeight: FontWeight.bold,
              ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
      Text(
        tr('Notre menu'),
        style: Theme.of(context).textTheme.titleLarge?.copyWith(color: RestoColors.blue),
      ),
    ]);
  }

  Widget _board(BuildContext context, List<_Row> rows, String currency) {
    if (rows.isEmpty) {
      return DoubleFrame(
        padding: const EdgeInsets.all(24),
        child: Center(child: Text(tr('Le menu sera bientôt disponible.'))),
      );
    }
    return LayoutBuilder(builder: (context, box) {
      // 3 produits côte à côte sur un grand écran, 2 sur une tablette, 1 sur
      // un téléphone. La dernière page, moins remplie, occupe tout l'écran.
      final perPage = box.maxWidth >= 1000
          ? _maxPerPage
          : box.maxWidth >= 640
              ? 2
              : 1;
      final pages = (rows.length / perPage).ceil();
      _pageCount = pages;
      final page = _page >= pages ? 0 : _page;
      final slice = rows.skip(page * perPage).take(perPage).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 700),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0.06, 0), end: Offset.zero).animate(animation),
                  child: child,
                ),
              ),
              child: Row(
                key: ValueKey('page-$page-$perPage-${slice.length}'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < slice.length; i++)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _productCard(
                          slice[i],
                          currency,
                          _frameColors.elementAt((page * perPage + i) % _frameColors.length),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(height: 40, child: pages > 1 ? _pager(page, pages) : null),
        ],
      );
    });
  }

  /// Grande carte d'un produit : photo, nom et prix.
  Widget _productCard(_Row row, String currency, Color color) {
    final p = row.product;
    return DoubleFrame(
      inner: color,
      expand: true,
      outerWidth: 6,
      innerWidth: 4,
      child: LayoutBuilder(builder: (context, box) {
        // Textes proportionnels à la taille de la carte (lisibles de loin).
        final nameSize = (box.maxHeight * 0.06).clamp(20.0, 56.0);
        final priceSize = (box.maxHeight * 0.07).clamp(22.0, 64.0);
        final textZone = nameSize * 2.6 + priceSize * 2.4;
        final photoHeight = (box.maxHeight - textZone).clamp(80.0, 2000.0);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(children: [
              SizedBox(
                width: double.infinity,
                height: photoHeight,
                child: ProductPhoto(url: p.imageUrl, height: photoHeight, semanticLabel: p.name),
              ),
              if (p.promoActive)
                Positioned(
                  top: 12,
                  left: 12,
                  child: PromoBadge(label: p.promoLabel?.isNotEmpty == true
                      ? p.promoLabel!
                      : discountLabel(p.price, p.effectivePrice)),
                ),
              if (!p.available)
                Positioned.fill(
                  child: Container(
                    color: Colors.white.withValues(alpha: 0.6),
                    alignment: Alignment.center,
                    child: Text(tr('Épuisé'),
                        style: TextStyle(
                            color: RestoColors.promo,
                            fontWeight: FontWeight.bold,
                            fontSize: nameSize)),
                  ),
                ),
            ]),
            Expanded(
              child: Container(
                color: color.withValues(alpha: 0.06),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(
                      p.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: nameSize, fontWeight: FontWeight.bold, color: RestoColors.ink, height: 1.1),
                    ),
                    Container(
                      padding: EdgeInsets.symmetric(horizontal: priceSize * 0.5, vertical: priceSize * 0.15),
                      decoration: BoxDecoration(
                        color: p.promoActive ? RestoColors.promo : color,
                        borderRadius: BorderRadius.circular(priceSize),
                        border: Border.all(color: RestoColors.yellow, width: 3),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (p.promoActive) ...[
                            Text(formatMoney(p.price, currency),
                                style: TextStyle(
                                    color: Colors.white70,
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: Colors.white70,
                                    fontSize: priceSize * 0.5)),
                            SizedBox(width: priceSize * 0.3),
                          ],
                          Text(formatMoney(p.effectivePrice, currency),
                              style: TextStyle(
                                  color: Colors.white, fontWeight: FontWeight.bold, fontSize: priceSize)),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }

  /// Indicateur de page du diaporama.
  Widget _pager(int page, int pages) {
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      for (var i = 0; i < pages; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: i == page ? 28 : 12,
          height: 12,
          decoration: BoxDecoration(
            color: i == page ? RestoColors.blue : Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: RestoColors.yellow, width: 2),
          ),
        ),
      const SizedBox(width: 12),
      Text(tr('Page {0} / {1}', [page + 1, pages]),
          style: const TextStyle(color: RestoColors.ink, fontWeight: FontWeight.w600)),
    ]);
  }
}
