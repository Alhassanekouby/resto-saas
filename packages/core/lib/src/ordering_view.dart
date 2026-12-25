import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'cart.dart';
import 'i18n.dart';
import 'catalog.dart';
import 'money.dart';
import 'offline.dart';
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

  @override
  State<OrderingView> createState() => _OrderingViewState();
}

class _OrderingViewState extends State<OrderingView> {
  final Cart _cart = Cart();
  final _customerName = TextEditingController();
  String? _categoryId;
  bool _sending = false;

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
  void dispose() {
    _cart.dispose();
    _customerName.dispose();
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
                final products = [
                  for (final p in prodSnap.data!.docs) MenuProduct.fromMap(p.id, p.data()),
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
          child: visible.isEmpty
              ? Center(child: Text(tr('Aucun produit dans cette catégorie.')))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                  children: [
                    for (final p in visible) _productCard(context, p, currency),
                  ],
                ),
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
                        tr('Voir le panier ({0}) · {1}', [_cart.itemCount, formatMoney(_cart.total, currency)])),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _productCard(BuildContext context, MenuProduct p, String currency) {
    final theme = Theme.of(context);
    return Card(
      child: ListTile(
        enabled: p.available,
        title: Text(p.name),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (p.description.isNotEmpty) Text(p.description),
            if (p.allergens.isNotEmpty)
              Text(
                tr('Allergènes : {0}', [p.allergens.map((a) => allergenLabels[a] ?? a).join(', ')]),
                style: theme.textTheme.bodySmall,
              ),
            if (!p.available)
              Text(tr('Indisponible pour le moment'),
                  style: TextStyle(color: theme.colorScheme.error)),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(formatMoney(p.effectivePrice, currency),
                style: theme.textTheme.titleMedium),
            if (p.promoPrice != null)
              Text(formatMoney(p.price, currency),
                  style: const TextStyle(decoration: TextDecoration.lineThrough)),
          ],
        ),
        onTap: p.available
            ? () async {
                final line = await showDialog<CartLine>(
                  context: context,
                  builder: (_) => _ProductOptionsDialog(product: p, currency: currency),
                );
                if (line != null) _cart.add(line);
              }
            : null,
      ),
    );
  }

  Widget _cartPanel(BuildContext context, String currency, {bool closeOnSubmit = false}) {
    return ListenableBuilder(
      listenable: _cart,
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
          if (widget.askCustomerName)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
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
              onPressed: _cart.isEmpty || _sending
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
                  : Text(tr('Commander · {0}', [formatMoney(_cart.total, currency)])),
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
              if (p.description.isNotEmpty) Text(p.description),
              for (final g in p.optionGroups) ...[
                const SizedBox(height: 16),
                Text(
                  '${g.name} · ${g.min > 0 ? 'obligatoire' : 'facultatif'}' '${g.max > 1 ? tr(' (jusqu\'à {0})', [g.max]) : ''}',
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
