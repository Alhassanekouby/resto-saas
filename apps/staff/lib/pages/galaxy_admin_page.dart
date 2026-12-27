import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api.dart';
import '../services/firebase_config.dart';

/// Super administrateur — Galaxie partenaire : annuaire public de tous les
/// restaurants de la plateforme (localisation, contacts, commande en ligne).
/// Une fois activée, les clients de chaque restaurant partenaire voient et
/// commandent dans tous les restaurants de la galaxie.
class GalaxyAdminTab extends StatefulWidget {
  const GalaxyAdminTab({super.key});

  @override
  State<GalaxyAdminTab> createState() => _GalaxyAdminTabState();
}

class _GalaxyAdminTabState extends State<GalaxyAdminTab> {
  String? _city; // cityKey
  bool _busy = false;

  final _settings = FirebaseFirestore.instance.collection('platform').doc('settings').snapshots();
  final _entries = FirebaseFirestore.instance.collection('marketplace').snapshots();

  Future<void> _run(Future<Map<String, dynamic>> Function() call, String Function(Map<String, dynamic>) ok) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await call();
      messenger.showSnackBar(SnackBar(content: Text(ok(r))));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _settings,
      builder: (context, settingsSnap) {
        final enabled = settingsSnap.data?.data()?['marketplaceEnabled'] == true;
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _entries,
          builder: (context, snap) {
            final all = snap.data?.docs ?? const <QueryDocumentSnapshot<Map<String, dynamic>>>[];
            final cities = <String, String>{};
            for (final d in all) {
              final key = d.data()['cityKey'] as String?;
              if (key != null) cities[key] = '${d.data()['city']}';
            }
            final sortedCities = cities.entries.toList()..sort((a, b) => a.key.compareTo(b.key));
            final shown = all.where((d) => _city == null || d.data()['cityKey'] == _city).toList()
              ..sort((a, b) => '${a.data()['name']}'.compareTo('${b.data()['name']}'));
            final listedCount = all.where((d) => d.data()['listed'] == true).length;

            return ListView(padding: const EdgeInsets.all(16), children: [
              FramedCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: const Icon(Icons.travel_explore, color: RestoColors.green, size: 32),
                    title: Text(tr('Activer la galaxie partenaire'),
                        style: Theme.of(context).textTheme.titleLarge),
                    subtitle: Text(tr('Les clients de chaque restaurant partenaire voient tous les restaurants de la plateforme (localisation, contacts) et peuvent y commander en ligne.')),
                    value: enabled,
                    onChanged: _busy
                        ? null
                        : (v) => _run(
                              () => Api.instance.setPlatformSettings(marketplaceEnabled: v),
                              (r) => v
                                  ? tr('Galaxie activée : {0} restaurant(s) visibles.', [r['listed'] ?? 0])
                                  : tr('Galaxie désactivée.'),
                            ),
                  ),
                  Text(tr('{0} restaurant(s) dans l\'annuaire, dont {1} visibles du public.', [all.length, listedCount])),
                  const SizedBox(height: 4),
                  Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    OutlinedButton.icon(
                      onPressed: () => launchUrl(Uri.parse(FirebaseConfig.clientAppUrl), webOnlyWindowName: '_blank'),
                      icon: const Icon(Icons.open_in_new),
                      label: Text(tr('Voir la galaxie côté client')),
                    ),
                    if (enabled)
                      TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () => _run(() => Api.instance.setPlatformSettings(marketplaceEnabled: true),
                                (r) => tr('Annuaire mis à jour : {0} restaurant(s) visibles.', [r['listed'] ?? 0])),
                        icon: const Icon(Icons.sync),
                        label: Text(tr('Mettre à jour l\'annuaire')),
                      ),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Text(tr('Restaurants'), style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                DropdownButton<String?>(
                  value: _city,
                  hint: Text(tr('Toutes les villes')),
                  items: [
                    DropdownMenuItem<String?>(value: null, child: Text(tr('Toutes les villes'))),
                    for (final c in sortedCities) DropdownMenuItem<String?>(value: c.key, child: Text(c.value)),
                  ],
                  onChanged: (v) => setState(() => _city = v),
                ),
              ]),
              const SizedBox(height: 8),
              if (snap.hasError) Text(tr('Erreur : {0}', [snap.error])),
              if (all.isEmpty && snap.hasData)
                Text(tr('Annuaire vide : activez la galaxie pour y ajouter les restaurants existants.')),
              for (final d in shown) _tile(context, d.data()),
            ]);
          },
        );
      },
    );
  }

  Widget _tile(BuildContext context, Map<String, dynamic> e) {
    final listed = e['listed'] == true;
    final country = countryByCode(e['country'] as String?);
    final gps = e['gps'] as Map?;
    final menu = Uri.parse(FirebaseConfig.clientAppUrl)
        .replace(queryParameters: {'c': '${e['companyId']}', 'r': '${e['restaurantId']}'});
    return Opacity(
      opacity: listed ? 1 : 0.55,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FramedCard(
          borderWidth: 3,
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: const Icon(Icons.restaurant, size: 32),
            title: Text('${e['name']} · ${e['companyName']}'),
            subtitle: Text([
              [e['address'], e['city'], '${country?.flag ?? ''} ${country?.name ?? ''}'.trim()]
                  .whereType<String>()
                  .where((s) => s.isNotEmpty)
                  .join(', '),
              [e['phone'], e['email']].whereType<String>().join(' · '),
              if (gps != null) 'GPS ${gps['lat']}, ${gps['lng']}',
              if (!listed) tr('Non visible (entreprise retirée, suspendue ou établissement fermé)'),
            ].where((s) => s.isNotEmpty).join('\n')),
            isThreeLine: true,
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: tr('Ouvrir le menu en ligne'),
                icon: const Icon(Icons.shopping_bag_outlined),
                onPressed: () => launchUrl(menu, webOnlyWindowName: '_blank'),
              ),
              PopupMenuButton<bool>(
                tooltip: tr('Visibilité de l\'entreprise'),
                onSelected: (v) => _run(
                  () => Api.instance.setCompanyMarketplace(companyId: '${e['companyId']}', listed: v),
                  (_) => v ? tr('Entreprise incluse dans la galaxie.') : tr('Entreprise retirée de la galaxie.'),
                ),
                itemBuilder: (_) => [
                  PopupMenuItem(value: true, child: Text(tr('Inclure l\'entreprise dans la galaxie'))),
                  PopupMenuItem(value: false, child: Text(tr('Retirer l\'entreprise de la galaxie'))),
                ],
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
