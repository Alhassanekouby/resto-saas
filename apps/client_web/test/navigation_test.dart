import 'package:flutter_test/flutter_test.dart';

import '../lib/navigation.dart';

void main() {
  test('le lien du QR code de table est reconnu', () {
    expect(
      parseRestaurantLink('https://saas-resto-prod-menu.web.app/?c=AbC123&r=xyz_9&t=12'),
      {'c': 'AbC123', 'r': 'xyz_9', 't': '12'},
    );
    expect(parseRestaurantLink('https://saas-resto-prod-menu.web.app/?c=AbC&r=xyz'), {'c': 'AbC', 'r': 'xyz'});
  });

  test('un QR code étranger est refusé', () {
    expect(parseRestaurantLink('WIFI:S:Maison;T:WPA;P:secret;;'), isNull);
    expect(parseRestaurantLink('https://exemple.com/?c=a'), isNull);
    expect(parseRestaurantLink('https://exemple.com/?c=a/b&r=c'), isNull);
    expect(parseRestaurantLink('javascript:alert(1)'), isNull);
  });
}
