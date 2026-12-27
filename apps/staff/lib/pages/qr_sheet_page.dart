import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:resto_core/resto_core.dart';

import '../services/firebase_config.dart';
import '../widgets/accessible_restaurants.dart';
import '../services/platform_actions.dart';

/// Planche de QR codes à imprimer : un par table, plus « à emporter ».
class QrSheetPage extends StatelessWidget {
  const QrSheetPage({super.key, required this.companyId, required this.restaurant});
  final String companyId;
  final RestaurantDoc restaurant;

  /// Lien encodé dans le QR code (les espaces sont encodés proprement).
  String linkFor(String? tableLabel) {
    final base = Uri.parse(FirebaseConfig.clientAppUrl);
    return base.replace(queryParameters: {
      'c': companyId,
      'r': restaurant.id,
      't': ?tableLabel,
    }).toString();
  }

  @override
  Widget build(BuildContext context) {
    final name = '${restaurant.data()?['name'] ?? ''}';
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('QR codes · {0}', [name])),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: () => printPage(context),
              icon: const Icon(Icons.print),
              label: Text(tr('Imprimer')),
            ),
          ),
        ],
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: restaurant.reference.collection('tables').snapshots(),
        builder: (context, s) {
          if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final labels = s.data!.docs.map((d) => '${d.data()['label']}').toList()..sort();
          return GridView.extent(
            maxCrossAxisExtent: 260,
            padding: const EdgeInsets.all(16),
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 0.78,
            children: [
              for (final label in labels) _card(context, name, tr('Table {0}', [label]), linkFor(label)),
              _card(context, name, tr('À emporter'), linkFor(null)),
            ],
          );
        },
      ),
    );
  }

  Widget _card(BuildContext context, String restaurantName, String title, String link) {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(restaurantName, style: const TextStyle(color: Colors.black54)),
            Text(title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.black)),
            const SizedBox(height: 8),
            Expanded(
              child: QrImageView(
                data: link,
                backgroundColor: Colors.white,
                errorCorrectionLevel: QrErrorCorrectLevel.M,
              ),
            ),
            Text(tr('Scannez pour commander'), style: const TextStyle(color: Colors.black87)),
          ],
        ),
      ),
    );
  }
}
