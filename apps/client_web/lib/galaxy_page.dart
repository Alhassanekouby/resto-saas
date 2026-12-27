import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:web/web.dart' as web;

/// Galaxie partenaire activée par la plateforme ?
Stream<bool> galaxyEnabled() => FirebaseFirestore.instance
    .collection('platform')
    .doc('settings')
    .snapshots()
    .map((s) => s.data()?['marketplaceEnabled'] == true)
    .handleError((_) => false);

/// Ouvre le menu en ligne d'un restaurant de la galaxie (vente à emporter).
void openRestaurantMenu(String companyId, String restaurantId) {
  final url = Uri.base.replace(queryParameters: {'c': companyId, 'r': restaurantId}, fragment: '');
  web.window.location.assign(url.toString());
}

/// Galaxie partenaire : tous les restaurants de la plateforme, filtrables
/// par ville, avec localisation, contacts et commande en ligne.
class GalaxyPage extends StatefulWidget {
  const GalaxyPage({super.key, this.currentCompanyId, this.currentRestaurantId, this.standalone = false});
  final String? currentCompanyId;
  final String? currentRestaurantId;

  /// Page d'accueil (lien sans établissement) : pas de bouton retour.
  final bool standalone;

  @override
  State<GalaxyPage> createState() => _GalaxyPageState();
}

class _GalaxyPageState extends State<GalaxyPage> {
  String? _city;
  String _search = '';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _entries = FirebaseFirestore.instance
      .collection('marketplace')
      .where('listed', isEqualTo: true)
      .snapshots();

  void _open(String url) => web.window.open(url, '_blank');

  String _mapUrl(Map<String, dynamic> e) {
    final gps = e['gps'] as Map?;
    final query = gps != null
        ? '${gps['lat']},${gps['lng']}'
        : [e['name'], e['address'], e['city']].whereType<String>().join(', ');
    return Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': query}).toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.standalone,
        title: Text(tr('Restaurants partenaires')),
        actions: const [LanguageButton()],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _entries,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text(tr('La galaxie partenaire n\'est pas disponible pour le moment.')));
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final all = snap.data!.docs.map((d) => d.data()).toList();
          final cities = <String, String>{};
          for (final e in all) {
            final key = e['cityKey'] as String?;
            if (key != null) cities[key] = '${e['city']}';
          }
          final sortedCities = cities.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
          final q = _search.toLowerCase();
          final shown = all.where((e) {
            if (_city != null && e['cityKey'] != _city) return false;
            if (q.isEmpty) return true;
            return [e['name'], e['companyName'], e['cuisineType'], e['address']]
                .whereType<String>()
                .any((v) => v.toLowerCase().contains(q));
          }).toList()
            ..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));

          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                FramedCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(tr('Commandez en ligne dans tous les restaurants partenaires.'),
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      SizedBox(
                        width: 320,
                        child: TextField(
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            labelText: tr('Rechercher un restaurant ou une cuisine'),
                          ),
                          onChanged: (v) => setState(() => _search = v.trim()),
                        ),
                      ),
                      DropdownButton<String?>(
                        value: _city,
                        hint: Text(tr('Toutes les villes')),
                        items: [
                          DropdownMenuItem<String?>(value: null, child: Text(tr('Toutes les villes'))),
                          for (final c in sortedCities)
                            DropdownMenuItem<String?>(value: c.key, child: Text(c.value)),
                        ],
                        onChanged: (v) => setState(() => _city = v),
                      ),
                    ]),
                  ]),
                ),
                const SizedBox(height: 12),
                Text(tr('{0} restaurant(s)', [shown.length])),
                const SizedBox(height: 8),
                if (shown.isEmpty) Text(tr('Aucun restaurant ne correspond à votre recherche.')),
                for (final e in shown) _card(context, e),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, Map<String, dynamic> e) {
    final here = e['companyId'] == widget.currentCompanyId && e['restaurantId'] == widget.currentRestaurantId;
    final country = countryByCode(e['country'] as String?);
    final phone = e['phone'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FramedCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.restaurant, color: RestoColors.green, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${e['name']}', style: Theme.of(context).textTheme.titleLarge),
                Text([e['companyName'], e['cuisineType']].whereType<String>().join(' · ')),
              ]),
            ),
            if (here) Chip(label: Text(tr('Vous êtes ici'))),
          ]),
          const SizedBox(height: 8),
          Text([
            e['address'],
            e['city'],
            if (country != null) '${country.flag} ${country.name}',
          ].whereType<String>().join(', ')),
          if (phone != null) Text(tr('Tél. {0}', [phone])),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: here ? () => Navigator.of(context).maybePop() : () => openRestaurantMenu('${e['companyId']}', '${e['restaurantId']}'),
              icon: const Icon(Icons.shopping_bag),
              label: Text(tr('Commander en ligne')),
            ),
            OutlinedButton.icon(
              onPressed: () => _open(_mapUrl(e)),
              icon: const Icon(Icons.map_outlined),
              label: Text(tr('Itinéraire')),
            ),
            if (phone != null)
              OutlinedButton.icon(
                onPressed: () => _open('tel:${phone.replaceAll(' ', '')}'),
                icon: const Icon(Icons.call),
                label: Text(tr('Appeler')),
              ),
          ]),
        ]),
      ),
    );
  }
}
