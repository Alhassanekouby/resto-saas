import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'display_page.dart';
import 'kiosk_page.dart';

/// Application client ouverte par le QR code de la table :
///   `https://…/?c=<entreprise>&r=<établissement>&t=<table>`
/// Sans paramètre t, la commande est « à emporter ».
/// Avec `mode=kiosk`, l'application devient une borne de commande ;
/// avec `mode=display`, l'écran public des numéros.
class ClientApp extends StatelessWidget {
  const ClientApp({super.key, required this.params, this.askLanguage = true});
  final Map<String, String> params;

  /// Faux quand le lien impose la langue (?lang=…) : pas d'écran de choix.
  final bool askLanguage;

  @override
  Widget build(BuildContext context) {
    return LanguageScope(
      child: MaterialApp(
      title: tr('Commander'),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E4F)),
        useMaterial3: true,
      ),
      home: _home(),
      ),
    );
  }

  Widget _home() {
    final companyId = params['c'];
    final restaurantId = params['r'];
    if (companyId == null || restaurantId == null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              tr('Scannez le QR code posé sur votre table pour voir le menu.'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final restaurantRef = FirebaseFirestore.instance
        .collection('companies')
        .doc(companyId)
        .collection('restaurants')
        .doc(restaurantId);
    // Écran public de la salle : ?mode=display
    if (params['mode'] == 'display') {
      return DisplayPage(restaurantRef: restaurantRef);
    }
    // Borne de commande : ?mode=kiosk
    if (params['mode'] == 'kiosk') {
      return KioskPage(restaurantRef: restaurantRef);
    }
    final page = ClientOrderingPage(restaurantRef: restaurantRef, tableLabel: params['t']);
    // Premier passage : le client choisit sa langue (sinon celle du pays).
    return askLanguage ? LanguageGate(child: page) : page;
  }
}

class ClientOrderingPage extends StatefulWidget {
  const ClientOrderingPage({super.key, required this.restaurantRef, this.tableLabel});
  final DocumentReference<Map<String, dynamic>> restaurantRef;
  final String? tableLabel;

  @override
  State<ClientOrderingPage> createState() => _ClientOrderingPageState();
}

class _ClientOrderingPageState extends State<ClientOrderingPage> {
  String? _orderId;

  @override
  Widget build(BuildContext context) {
    final orderId = _orderId;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Align(alignment: Alignment.centerRight, child: LanguageButton()),
            Expanded(
              child: orderId != null
                  ? OrderStatusView(
                      orderRef: widget.restaurantRef.collection('orders').doc(orderId),
                      onNewOrder: () => setState(() => _orderId = null),
                    )
                  : OrderingView(
                      restaurantRef: widget.restaurantRef,
                      channel: 'qr',
                      orderType: widget.tableLabel == null ? 'takeaway' : 'dine_in',
                      tableLabel: widget.tableLabel,
                      onOrderPlaced: (result) => setState(() => _orderId = result.orderId),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
