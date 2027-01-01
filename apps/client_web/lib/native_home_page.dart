import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'galaxy_page.dart';
import 'navigation.dart';
import 'platform/device.dart';
import 'scan_page.dart';

/// Accueil de l'appli téléphone : scanner le QR code de la table, reprendre
/// le dernier restaurant, ou parcourir les restaurants partenaires.
class NativeHomePage extends StatefulWidget {
  const NativeHomePage({super.key});

  @override
  State<NativeHomePage> createState() => _NativeHomePageState();
}

class _NativeHomePageState extends State<NativeHomePage> {
  final Stream<bool> _galaxy = galaxyEnabled();
  Future<DocumentSnapshot<Map<String, dynamic>>>? _last;
  Map<String, String>? _lastParams;

  @override
  void initState() {
    super.initState();
    _loadLast();
  }

  void _loadLast() {
    final saved = storageGet(lastRestaurantKey)?.split('|');
    if (saved == null || saved.length != 2) return;
    _lastParams = {'c': saved.first, 'r': saved.last};
    _last = FirebaseFirestore.instance
        .collection('companies')
        .doc(saved.first)
        .collection('restaurants')
        .doc(saved.last)
        .get();
  }

  Future<void> _scan() async {
    final params = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(builder: (_) => const ScanPage()),
    );
    if (params == null || !mounted) return;
    openRestaurant(context, params);
    setState(_loadLast);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Align(alignment: Alignment.centerRight, child: LanguageButton()),
            const SizedBox(height: 12),
            const Icon(Icons.restaurant_menu, size: 72, color: RestoColors.green),
            const SizedBox(height: 12),
            Text(
              tr('Bienvenue'),
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold, color: RestoColors.ink),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Scannez le QR code de votre table pour voir le menu, commander et payer.'),
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 24),
            DoubleFrame(
              inner: RestoColors.blue,
              padding: const EdgeInsets.all(16),
              child: FilledButton.icon(
                onPressed: _scan,
                icon: const Icon(Icons.qr_code_scanner, size: 28),
                label: Text(tr('Scanner le QR code')),
                style: FilledButton.styleFrom(
                  backgroundColor: RestoColors.blue,
                  minimumSize: const Size.fromHeight(64),
                  textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            if (_last != null) ...[
              const SizedBox(height: 16),
              FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                future: _last,
                builder: (context, s) {
                  final name = s.data?.data()?['name'];
                  if (name == null) return const SizedBox.shrink();
                  return DoubleFrame(
                    inner: RestoColors.green,
                    padding: const EdgeInsets.all(8),
                    child: ListTile(
                      leading: const Icon(Icons.history, color: RestoColors.green),
                      title: Text(tr('Reprendre : {0}', ['$name'])),
                      subtitle: Text(tr('Commande à emporter')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => openRestaurant(context, _lastParams!),
                    ),
                  );
                },
              ),
            ],
            StreamBuilder<bool>(
              stream: _galaxy,
              builder: (context, g) => g.data == true
                  ? Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: DoubleFrame(
                        inner: RestoColors.purple,
                        padding: const EdgeInsets.all(8),
                        child: ListTile(
                          leading: const Icon(Icons.travel_explore, color: RestoColors.purple),
                          title: Text(tr('Restaurants partenaires')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                            builder: (_) => const GalaxyPage(),
                          )),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
