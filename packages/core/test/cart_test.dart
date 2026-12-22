import 'package:flutter_test/flutter_test.dart';
import 'package:resto_core/resto_core.dart';

MenuProduct riz() => MenuProduct.fromMap('riz', {
      'name': 'Riz gras',
      'categoryId': 'plats',
      'price': 45000,
      'available': true,
      'status': 'active',
      'optionGroups': [
        {
          'name': 'Sauce',
          'min': 1,
          'max': 1,
          'options': [
            {'name': 'Arachide', 'price': 0},
            {'name': 'Feuille', 'price': 5000},
          ],
        },
      ],
    });

void main() {
  test('le panier calcule comme le serveur (prix + options) × quantité', () {
    final cart = Cart();
    cart.add(CartLine(
      product: riz(),
      options: const [ChosenOption(group: 'Sauce', name: 'Feuille', price: 5000)],
      quantity: 2,
    ));
    expect(cart.total, 100000);
    expect(cart.itemCount, 2);
  });

  test('deux lignes identiques se regroupent, une note différente non', () {
    final cart = Cart();
    const sauce = [ChosenOption(group: 'Sauce', name: 'Arachide', price: 0)];
    cart.add(CartLine(product: riz(), options: sauce, quantity: 1));
    cart.add(CartLine(product: riz(), options: sauce, quantity: 1));
    cart.add(CartLine(product: riz(), options: sauce, quantity: 1, note: 'sans piment'));
    expect(cart.lines.length, 2);
    expect(cart.lines.first.quantity, 2);
  });

  test('le format envoyé au serveur regroupe les choix par groupe', () {
    final line = CartLine(
      product: riz(),
      options: const [ChosenOption(group: 'Sauce', name: 'Feuille', price: 5000)],
      quantity: 1,
    );
    expect(line.toItem(), {
      'productId': 'riz',
      'quantity': 1,
      'selections': [
        {'group': 'Sauce', 'choices': ['Feuille']},
      ],
    });
  });

  test('chaque modification du panier change la clé de commande', () {
    final cart = Cart();
    final before = cart.idempotencyKey;
    cart.add(CartLine(product: riz(), options: const [], quantity: 1));
    expect(cart.idempotencyKey, isNot(before));
    expect(cart.idempotencyKey.length, 24);
  });

  test('un produit suspendu ou inactif est indisponible', () {
    final p = MenuProduct.fromMap('x', {'name': 'X', 'price': 1, 'available': false, 'status': 'active'});
    expect(p.available, isFalse);
  });
}
