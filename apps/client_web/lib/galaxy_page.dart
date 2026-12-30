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

/// Galaxie partenaire : les restaurants de la plateforme situés dans le pays
/// du client (celui du restaurant d'où il vient, sinon celui de son
/// navigateur), filtrables par ville. En voyage, le client choisit le pays
/// de son séjour pour afficher les restaurants de ce pays.
class GalaxyPage extends StatefulWidget {
  const GalaxyPage({super.key, this.currentCompanyId, this.currentRestaurantId, this.standalone = false});
  final String? currentCompanyId;
  final String? currentRestaurantId;

  /// Page d'accueil (lien sans établissement) : pas de bouton retour.
  final bool standalone;

  @override
  State<GalaxyPage> createState() => _GalaxyPageState();
}

const _countryStorageKey = 'resto.galaxy.country';

String? _savedCountry() {
  try {
    return web.window.localStorage.getItem(_countryStorageKey);
  } catch (_) {
    return null;
  }
}

void _saveCountry(String code) {
  try {
    web.window.localStorage.setItem(_countryStorageKey, code);
  } catch (_) {}
}

class _GalaxyPageState extends State<GalaxyPage> {
  String? _city;
  String _search = '';

  /// Pays affiché ; null tant qu'il n'est pas déterminé.
  String? _country;

  /// Pays « de résidence » détecté : sert à proposer le retour au pays.
  String? _homeCountry;

  /// Pays par défaut : restaurant d'origine, dernier choix, navigateur,
  /// sinon le pays qui compte le plus de restaurants.
  String _defaultCountry(List<Map<String, dynamic>> all, Map<String, int> counts) {
    for (final e in all) {
      if (e['companyId'] == widget.currentCompanyId && e['restaurantId'] == widget.currentRestaurantId) {
        final c = e['country'] as String?;
        if (c != null) return c;
      }
    }
    final saved = _savedCountry();
    if (saved != null && counts.containsKey(saved)) return saved;
    final fromBrowser = countryFromLocale(web.window.navigator.language)?.code;
    if (fromBrowser != null && counts.containsKey(fromBrowser)) return fromBrowser;
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.isEmpty ? '' : sorted.first.key;
  }

  void _chooseCountry(String code) {
    _saveCountry(code);
    setState(() {
      _country = code;
      _city = null;
    });
  }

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
          final counts = <String, int>{};
          for (final e in all) {
            final c = e['country'] as String?;
            if (c != null) counts[c] = (counts[c] ?? 0) + 1;
          }
          if (_country == null && all.isNotEmpty) {
            _country = _defaultCountry(all, counts);
            _homeCountry = _country;
          }
          final inCountry = all.where((e) => _country == null || _country!.isEmpty || e['country'] == _country).toList();
          final cities = <String, String>{};
          for (final e in inCountry) {
            final key = e['cityKey'] as String?;
            if (key != null) cities[key] = '${e['city']}';
          }
          final sortedCities = cities.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
          final q = _search.toLowerCase();
          final shown = inCountry.where((e) {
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
                      _countryPicker(context, counts),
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
                if (_homeCountry != null && _country != _homeCountry && countryByCode(_homeCountry) != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: TextButton.icon(
                      onPressed: () => _chooseCountry(_homeCountry!),
                      icon: const Icon(Icons.home_outlined),
                      label: Text(tr('Revenir aux restaurants de mon pays ({0})',
                          ['${countryByCode(_homeCountry)!.flag} ${countryByCode(_homeCountry)!.name}'])),
                    ),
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

  /// Pays affiché + bouton « En voyage » : liste des pays de la galaxie.
  Widget _countryPicker(BuildContext context, Map<String, int> counts) {
    final current = countryByCode(_country);
    return Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (current != null)
        Chip(
          avatar: Text(current.flag),
          label: Text(tr('Restaurants : {0}', [current.name])),
        ),
      FilledButton.icon(
        onPressed: () => _travelDialog(context, counts),
        icon: const Icon(Icons.flight_takeoff),
        label: Text(tr('En voyage ? Voir les restaurants d\'un autre pays')),
      ),
    ]);
  }

  /// Choix du pays du séjour : tous les pays d'Afrique de l'Ouest, avec le
  /// nombre de restaurants partenaires (ceux sans restaurant sont grisés).
  Future<void> _travelDialog(BuildContext context, Map<String, int> counts) async {
    final countries = [...westAfricanCountries]
      ..sort((a, b) {
        final byCount = ((counts[b.code] ?? 0) > 0 ? 1 : 0).compareTo((counts[a.code] ?? 0) > 0 ? 1 : 0);
        return byCount != 0 ? byCount : a.name.compareTo(b.name);
      });
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Row(children: [
          const Icon(Icons.flight_takeoff, color: RestoColors.green),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('Dans quel pays voyagez-vous ?'))),
        ]),
        children: [
          for (final c in countries)
            SimpleDialogOption(
              onPressed: (counts[c.code] ?? 0) > 0 ? () => Navigator.of(dialogContext).pop(c.code) : null,
              child: Opacity(
                opacity: (counts[c.code] ?? 0) > 0 ? 1 : 0.45,
                child: Row(children: [
                  Text(c.flag, style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(c.name,
                        style: c.code == _country ? const TextStyle(fontWeight: FontWeight.bold) : null),
                  ),
                  Text((counts[c.code] ?? 0) > 0
                      ? tr('{0} restaurant(s)', [counts[c.code]])
                      : tr('Bientôt')),
                ]),
              ),
            ),
        ],
      ),
    );
    if (chosen != null) _chooseCountry(chosen);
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
