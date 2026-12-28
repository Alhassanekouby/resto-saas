import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'cart.dart';
import 'countries.dart';
import 'i18n.dart';
import 'catalog.dart';
import 'money.dart';
import 'offline.dart';
import 'theme.dart';
import 'order_api.dart';

/// Écran de commande partagé : menu, personnalisation, panier, envoi.
/// Utilisé par le client (QR code), le serveur (C4) et bientôt la borne.
class OrderingView extends StatefulWidget {
  const OrderingView({
    super.key,
    required this.restaurantRef,
    required this.channel,
    required this.orderType,
    this.tableLabel,
    this.askCustomerName = true,
    required this.onOrderPlaced,
    this.offlineQueue,
    this.onQueued,
    this.coupons,
  });

  final DocumentReference<Map<String, dynamic>> restaurantRef;
  final String channel; // 'qr' | 'waiter' | 'kiosk'
  final String orderType; // 'dine_in' | 'takeaway'
  final String? tableLabel;
  final bool askCustomerName;
  final void Function(OrderResult result) onOrderPlaced;

  /// O1 — Si fourni, une commande prise sans connexion est mise en attente
  /// sur l'appareil au lieu d'être refusée.
  final OrderQueue? offlineQueue;
  final void Function(PendingOrder order)? onQueued;

  /// Codes promo (menu QR code et vente à emporter, client connecté).
  final CouponSupport? coupons;

  @override
  State<OrderingView> createState() => _OrderingViewState();
}

class _OrderingViewState extends State<OrderingView> {
  final Cart _cart = Cart();
  final _customerName = TextEditingController();
  String? _categoryId;
  bool _sending = false;

  // Code promo appliqué au panier (recalculé quand le panier change).
  final _couponField = TextEditingController();
  CouponQuote? _coupon;
  String? _couponError;
  bool _couponBusy = false;
  int _couponCartTotal = 0;
  // Le panier s'affiche aussi dans une feuille du bas : elle écoute ce compteur.
  final _couponTick = ValueNotifier<int>(0);

  void _couponSetState(VoidCallback fn) {
    setState(fn);
    _couponTick.value++;
  }

  // Créés une seule fois : sinon chaque setState relancerait les lectures.
  late final Future<DocumentSnapshot<Map<String, dynamic>>> _restaurant =
      widget.restaurantRef.get();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _categories = widget
      .restaurantRef
      .collection('categories')
      .where('active', isEqualTo: true)
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _products = widget
      .restaurantRef
      .collection('products')
      .where('status', isEqualTo: 'active')
      .snapshots();

  @override
  void initState() {
    super.initState();
    _cart.addListener(_onCartChanged);
  }

  /// Le panier change : la réduction est recalculée par le serveur.
  void _onCartChanged() {
    final coupon = _coupon;
    if (coupon == null || _couponBusy || _cart.total == _couponCartTotal) return;
    if (_cart.isEmpty) {
      _removeCoupon();
      return;
    }
    _applyCoupon(coupon.code);
  }

  void _removeCoupon() {
    if (!mounted) return;
    _couponSetState(() {
      _coupon = null;
      _couponError = null;
      _couponField.clear();
    });
  }

  Future<void> _applyCoupon(String code) async {
    if (code.trim().isEmpty || _cart.isEmpty) return;
    _couponSetState(() {
      _couponBusy = true;
      _couponError = null;
    });
    final total = _cart.total;
    try {
      final quote = await previewCoupon(
        companyId: widget.restaurantRef.parent.parent!.id,
        restaurantId: widget.restaurantRef.id,
        cart: _cart,
        code: code,
      );
      if (!mounted) return;
      _couponSetState(() {
        _coupon = quote;
        _couponCartTotal = total;
      });
    } on OrderException catch (e) {
      if (!mounted) return;
      _couponSetState(() {
        _coupon = null;
        _couponError = e.message;
      });
    } finally {
      if (mounted) _couponSetState(() => _couponBusy = false);
    }
    // Le panier a encore changé pendant le calcul : on recommence.
    if (mounted && _coupon != null && _cart.total != _couponCartTotal) _onCartChanged();
  }

  Widget _couponBox(String currency) {
    final support = widget.coupons!;
    final coupon = _coupon;
    if (!support.hasAccount()) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: OutlinedButton.icon(
          onPressed: () async {
            await support.onSignIn();
            if (mounted) _couponSetState(() {});
          },
          icon: const Icon(Icons.local_offer_outlined),
          label: Text(tr('Un code promo ? Connectez-vous')),
        ),
      );
    }
    if (coupon != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: FramedCard(
          borderWidth: 3,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.local_offer, color: RestoColors.promo),
            title: Text(tr('Code {0} : -{1}', [coupon.code, formatMoney(coupon.discount, currency)])),
            subtitle: coupon.label == null ? null : Text(couponLabel(coupon.label!)),
            trailing: IconButton(
              tooltip: tr('Retirer le code promo'),
              icon: const Icon(Icons.close),
              onPressed: _removeCoupon,
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _couponField,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: tr('Code promo'),
              errorText: _couponError,
              errorMaxLines: 3,
              border: const OutlineInputBorder(),
            ),
            onSubmitted: _applyCoupon,
          ),
        ),
        const SizedBox(width: 8),
        FilledButton.tonal(
          onPressed: _couponBusy || _cart.isEmpty ? null : () => _applyCoupon(_couponField.text),
          child: _couponBusy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(tr('Appliquer')),
        ),
      ]),
    );
  }

  /// Commission de la plateforme recopiée sur l'établissement (frais de
  /// service payés par le client en plus, hors TVA).
  Map<String, dynamic>? _commission;

  /// Frais de service plateforme estimés pour le panier.
  int get _fee {
    final c = _commission;
    if (c == null || _cart.isEmpty) return 0;
    final bp = (c['percentBp'] as num?)?.toInt() ?? 0;
    final fixed = (c['fixed'] as num?)?.toInt() ?? 0;
    return (_payable * bp / 10000).round() + fixed;
  }

  /// Ligne de détail des frais dans le panier (le total les inclut toujours).
  bool get _showFee => _commission?['show'] != false && _fee > 0;

  /// Montant à payer par le client : total + frais de service de la
  /// plateforme (collectés par le restaurant).
  int get _toPay => _payable + _fee;

  /// Total à payer, après réduction éventuelle.
  int get _payable {
    final coupon = _coupon;
    if (coupon == null || _couponBusy || _cart.total != _couponCartTotal) return _cart.total;
    return _cart.total - coupon.discount;
  }

  @override
  void dispose() {
    _cart.removeListener(_onCartChanged);
    _cart.dispose();
    _customerName.dispose();
    _couponField.dispose();
    _couponTick.dispose();
    super.dispose();
  }

  Future<void> _submit(String currency) async {
    if (_cart.isEmpty || _sending) return;
    setState(() => _sending = true);
    final payload = buildOrderPayload(
      companyId: widget.restaurantRef.parent.parent!.id,
      restaurantId: widget.restaurantRef.id,
      cart: _cart,
      channel: widget.channel,
      orderType: widget.orderType,
      tableLabel: widget.tableLabel,
      customerName: _customerName.text.trim(),
      coupon: _coupon,
    );
    final queue = widget.offlineQueue;
    try {
      if (queue != null && !queue.isOnline) {
        await _queue(queue, payload, currency);
        return;
      }
      final result = await sendOrderPayload(payload);
      _cart.clear();
      _customerName.clear();
      _removeCoupon();
      widget.onOrderPlaced(result);
    } on OrderException catch (e) {
      if (queue != null && e.isNetworkError) {
        await _queue(queue, payload, currency);
        return;
      }
      if (!mounted) return;
      final extra = e.serverTotal != null
          ? tr('\nNouveau total : {0}', [formatMoney(e.serverTotal!, currency)])
          : '';
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Commande non envoyée')),
          content: Text('${e.message}$extra'),
          actions: [
            FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK')),
          ],
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _queue(OrderQueue queue, Map<String, dynamic> payload, String currency) async {
    final where = widget.tableLabel != null && widget.tableLabel!.isNotEmpty
        ? tr('Table {0}', [widget.tableLabel])
        : (widget.orderType == 'takeaway' ? tr('À emporter') : tr('Sur place'));
    final name = _customerName.text.trim();
    final order = PendingOrder(
      payload: payload,
      label: tr('{0}{1} · {2} article(s)', [where, name.isNotEmpty ? ' · $name' : '', _cart.itemCount]),
      total: _cart.total,
      currency: currency,
      createdAt: DateTime.now(),
    );
    await queue.enqueue(order);
    _cart.clear();
    _customerName.clear();
    widget.onQueued?.call(order);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      future: _restaurant,
      builder: (context, restaurantSnap) {
        if (restaurantSnap.hasError) {
          return Center(child: Text(tr('Ce restaurant est introuvable ou fermé.')));
        }
        if (!restaurantSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final restaurant = restaurantSnap.data!.data();
        _commission = (restaurant?['platformCommission'] as Map?)?.cast<String, dynamic>();
        if (restaurant == null) {
          return Center(child: Text(tr('Ce restaurant est introuvable ou fermé.')));
        }
        final currency = '${restaurant['currency'] ?? ''}';

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _categories,
          builder: (context, catSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _products,
              builder: (context, prodSnap) {
                if (catSnap.hasError || prodSnap.hasError) {
                  return Center(child: Text(tr('Erreur : {0}', [catSnap.error ?? prodSnap.error])));
                }
                if (!catSnap.hasData || !prodSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final categories = [...catSnap.data!.docs]..sort((a, b) =>
                    ((a.data()['position'] as num?) ?? 0)
                        .compareTo((b.data()['position'] as num?) ?? 0));
                // Les offres suivent le jour d'activité du pays de l'établissement.
                final today = businessDayKey(DateTime.now().toUtc(), countryOfRestaurant(restaurant));
                final products = [
                  for (final p in prodSnap.data!.docs) MenuProduct.fromMap(p.id, p.data(), today: today),
                ]..sort((a, b) => a.name.compareTo(b.name));

                return _layout(context, restaurant, currency, categories, products);
              },
            );
          },
        );
      },
    );
  }

  Widget _layout(
    BuildContext context,
    Map<String, dynamic> restaurant,
    String currency,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> categories,
    List<MenuProduct> products,
  ) {
    final selected = _categoryId ?? (categories.isEmpty ? null : categories.first.id);
    final visible = products.where((p) => p.categoryId == selected).toList();
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final menu = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            [
              '${restaurant['name'] ?? ''}',
              if (widget.tableLabel != null) tr('Table {0}', [widget.tableLabel]),
              if (widget.orderType == 'takeaway') tr('À emporter'),
            ].join(' · '),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        SizedBox(
          height: 56,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              for (final c in categories)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(localizedField(c.data(), 'name')),
                    selected: c.id == selected,
                    onSelected: (_) => setState(() => _categoryId = c.id),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, constraints) {
            // Grille d'aperçus encadrés : 1 colonne sur téléphone, plus sur grand écran.
            final columns = (constraints.maxWidth / 300).floor().clamp(1, 4);
            final promos = products.where((p) => p.promoActive && p.available).toList();
            return CustomScrollView(
              slivers: [
                if (promos.isNotEmpty)
                  SliverToBoxAdapter(child: _promoStrip(context, promos, currency)),
                if (visible.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: Text(tr('Aucun produit dans cette catégorie.'))),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                    sliver: SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 14,
                        crossAxisSpacing: 14,
                        // Hauteur qui suit la taille du texte choisie par l'utilisateur.
                        mainAxisExtent: 300 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6).toDouble(),
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, i) => _productCard(context, visible[i], currency),
                        childCount: visible.length,
                      ),
                    ),
                  ),
              ],
            );
          }),
        ),
      ],
    );

    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: menu),
          const VerticalDivider(width: 1),
          SizedBox(width: 380, child: _cartPanel(context, currency)),
        ],
      );
    }

    return Stack(
      children: [
        Positioned.fill(child: menu),
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: ListenableBuilder(
            listenable: _cart,
            builder: (context, _) => _cart.isEmpty
                ? const SizedBox.shrink()
                : FilledButton(
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => SizedBox(
                        height: MediaQuery.sizeOf(context).height * 0.85,
                        child: _cartPanel(context, currency, closeOnSubmit: true),
                      ),
                    ),
                    child: Text(
                        tr('Voir le panier ({0}) · {1}', [_cart.itemCount, formatMoney(_toPay, currency)])),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _open(BuildContext context, MenuProduct p, String currency) async {
    final line = await showDialog<CartLine>(
      context: context,
      builder: (_) => _ProductOptionsDialog(product: p, currency: currency),
    );
    if (line != null) _cart.add(line);
  }

  /// Bandeau « Offres du moment » : les produits en promotion aujourd'hui.
  Widget _promoStrip(BuildContext context, List<MenuProduct> promos, String currency) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(children: [
            const Icon(Icons.local_offer, color: RestoColors.promo),
            const SizedBox(width: 8),
            Text(tr('Offres du moment'),
                style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
          ]),
        ),
        SizedBox(
          height: 128 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.5).toDouble(),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: promos.length,
            separatorBuilder: (context, index) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final p = promos[i];
              return SizedBox(
                width: 300,
                child: FramedCard(
                  borderWidth: 5,
                  padding: const EdgeInsets.all(8),
                  semanticLabel: tr('Offre : {0}, {1} au lieu de {2}',
                      [p.name, formatMoney(p.effectivePrice, currency), formatMoney(p.price, currency)]),
                  onTap: () => _open(context, p, currency),
                  child: Row(children: [
                    SizedBox(width: 96, child: ProductPhoto(url: p.imageUrl, height: 96)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PromoBadge(label: p.promoLabel?.isNotEmpty == true
                              ? p.promoLabel!
                              : discountLabel(p.price, p.effectivePrice)),
                          const SizedBox(height: 4),
                          Text(p.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                          Text(formatMoney(p.effectivePrice, currency),
                              style: theme.textTheme.titleMedium?.copyWith(color: RestoColors.promo)),
                        ],
                      ),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Aperçu encadré d'un produit : photo, nom, description, allergènes, prix.
  Widget _productCard(BuildContext context, MenuProduct p, String currency) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: p.available ? 1 : 0.6,
      child: FramedCard(
        padding: const EdgeInsets.all(10),
        semanticLabel: '${p.name}, ${formatMoney(p.effectivePrice, currency)}',
        onTap: p.available ? () => _open(context, p, currency) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(children: [
              ProductPhoto(url: p.imageUrl, height: 130, semanticLabel: p.name),
              if (p.promoActive)
                Positioned(
                  top: 8,
                  left: 8,
                  child: PromoBadge(label: p.promoLabel?.isNotEmpty == true
                      ? p.promoLabel!
                      : discountLabel(p.price, p.effectivePrice)),
                ),
            ]),
            const SizedBox(height: 8),
            Text(p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold, color: RestoColors.ink)),
            if (p.description.isNotEmpty)
              Text(p.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(color: RestoColors.ink)),
            if (p.allergens.isNotEmpty)
              Text(
                tr('Allergènes : {0}', [p.allergens.map((a) => allergenLabels[a] ?? a).join(', ')]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: RestoColors.yellowDark),
              ),
            const Spacer(),
            Row(children: [
              Text(formatMoney(p.effectivePrice, currency),
                  style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: p.promoActive ? RestoColors.promo : RestoColors.ink)),
              const SizedBox(width: 8),
              if (p.promoActive)
                Text(formatMoney(p.price, currency),
                    style: theme.textTheme.bodyMedium?.copyWith(
                        decoration: TextDecoration.lineThrough, color: Colors.black54)),
              const Spacer(),
              if (p.available)
                const Icon(Icons.add_circle, color: RestoColors.green, size: 32)
              else
                Text(tr('Indisponible pour le moment'),
                    style: TextStyle(color: theme.colorScheme.error)),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _cartPanel(BuildContext context, String currency, {bool closeOnSubmit = false}) {
    return ListenableBuilder(
      listenable: Listenable.merge([_cart, _couponTick]),
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(tr('Panier'), style: Theme.of(context).textTheme.titleLarge),
          ),
          Expanded(
            child: _cart.isEmpty
                ? Center(child: Text(tr('Votre panier est vide.')))
                : ListView(
                    children: [
                      for (final l in _cart.lines)
                        ListTile(
                          title: Text(l.product.name),
                          subtitle: Text([
                            for (final o in l.options) o.name,
                            if (l.note != null && l.note!.isNotEmpty) '« ${l.note} »',
                            formatMoney(l.lineTotal, currency),
                          ].join(' · ')),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: tr('Retirer un'),
                                icon: const Icon(Icons.remove_circle_outline),
                                onPressed: () => _cart.setQuantity(l, l.quantity - 1),
                              ),
                              Text('${l.quantity}'),
                              IconButton(
                                tooltip: tr('Ajouter un'),
                                icon: const Icon(Icons.add_circle_outline),
                                onPressed: () => _cart.setQuantity(l, l.quantity + 1),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          if (widget.coupons != null && !_cart.isEmpty) _couponBox(currency),
          if (_showFee)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(children: [
                Expanded(child: Text(tr('Frais de service plateforme'))),
                Text(formatMoney(_fee, currency)),
              ]),
            ),
          if (widget.askCustomerName)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _customerName,
                decoration: InputDecoration(
                  labelText: tr('Votre prénom (facultatif)'),
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: FilledButton(
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              onPressed: _cart.isEmpty || _sending || _couponBusy
                  ? null
                  : () async {
                      final navigator = Navigator.of(context);
                      await _submit(currency);
                      if (closeOnSubmit && _cart.isEmpty && navigator.canPop()) {
                        navigator.pop();
                      }
                    },
              child: _sending
                  ? const SizedBox(
                      height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tr('Commander · {0}', [formatMoney(_toPay, currency)])),
            ),
          ),
        ],
      ),
    );
  }
}

/// Choix des options, de la quantité et d'une note pour un produit.
class _ProductOptionsDialog extends StatefulWidget {
  const _ProductOptionsDialog({required this.product, required this.currency});
  final MenuProduct product;
  final String currency;

  @override
  State<_ProductOptionsDialog> createState() => _ProductOptionsDialogState();
}

class _ProductOptionsDialogState extends State<_ProductOptionsDialog> {
  late final Map<String, Set<String>> _chosen = {
    for (final g in widget.product.optionGroups) g.name: <String>{},
  };
  int _quantity = 1;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  List<ChosenOption> get _options => [
        for (final g in widget.product.optionGroups)
          for (final o in g.options)
            if (_chosen[g.name]!.contains(o.name))
              ChosenOption(group: g.name, name: o.name, price: o.price),
      ];

  /// Premier groupe dont le nombre de choix n'est pas respecté.
  OptionGroup? get _incomplete {
    for (final g in widget.product.optionGroups) {
      final n = _chosen[g.name]!.length;
      if (n < g.min || n > g.max) return g;
    }
    return null;
  }

  int get _total =>
      (widget.product.effectivePrice + _options.fold<int>(0, (s, o) => s + o.price)) * _quantity;

  void _toggle(OptionGroup g, String name) {
    setState(() {
      final set = _chosen[g.name]!;
      if (g.max == 1) {
        set
          ..clear()
          ..add(name);
      } else if (set.contains(name)) {
        set.remove(name);
      } else if (set.length < g.max) {
        set.add(name);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final theme = Theme.of(context);
    final missing = _incomplete;

    return AlertDialog(
      title: Text(p.name),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (p.imageUrl != null && p.imageUrl!.isNotEmpty) ...[
                ProductPhoto(url: p.imageUrl, height: 220, semanticLabel: p.name),
                const SizedBox(height: 12),
              ],
              if (p.promoActive)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    PromoBadge(label: p.promoLabel?.isNotEmpty == true
                        ? p.promoLabel!
                        : discountLabel(p.price, p.effectivePrice)),
                    const SizedBox(width: 8),
                    Text(tr('{0} au lieu de {1}', [
                      formatMoney(p.effectivePrice, widget.currency),
                      formatMoney(p.price, widget.currency),
                    ])),
                  ]),
                ),
              if (p.description.isNotEmpty) Text(p.description, style: theme.textTheme.bodyLarge),
              if (p.allergens.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(tr('⚠ Allergènes : {0}', [p.allergens.map((a) => allergenLabels[a] ?? a).join(', ')]),
                    style: theme.textTheme.bodyMedium?.copyWith(color: RestoColors.yellowDark)),
              ],
              for (final g in p.optionGroups) ...[
                const SizedBox(height: 16),
                Text(
                  '${g.name} · ${g.min > 0 ? tr('obligatoire') : tr('facultatif')}' '${g.max > 1 ? tr(' (jusqu\'à {0})', [g.max]) : ''}',
                  style: theme.textTheme.titleSmall,
                ),
                for (final o in g.options)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    enabled: o.available,
                    value: _chosen[g.name]!.contains(o.name),
                    title: Text(o.name),
                    secondary: o.price > 0
                        ? Text('+ ${formatMoney(o.price, widget.currency)}')
                        : null,
                    onChanged: (_) => _toggle(g, o.name),
                  ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                maxLength: 140,
                decoration: InputDecoration(
                  labelText: tr('Remarque (ex. sans piment)'),
                  border: const OutlineInputBorder(),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
                  ),
                  Text('$_quantity', style: theme.textTheme.titleLarge),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: _quantity < p.maxQuantity
                        ? () => setState(() => _quantity++)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(tr('Annuler'))),
        FilledButton(
          onPressed: missing != null
              ? null
              : () => Navigator.of(context).pop(CartLine(
                    product: p,
                    options: _options,
                    quantity: _quantity,
                    note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                  )),
          child: Text(missing != null
              ? tr('Choisissez : {0}', [missing.name])
              : tr('Ajouter · {0}', [formatMoney(_total, widget.currency)])),
        ),
      ],
    );
  }
}
