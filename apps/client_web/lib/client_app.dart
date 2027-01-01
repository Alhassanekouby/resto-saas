import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'account_pages.dart';
import 'display_page.dart';
import 'galaxy_page.dart';
import 'kiosk_page.dart';
import 'menu_board_page.dart';
import 'native_home_page.dart';
import 'platform/device.dart';

/// Application client ouverte par le QR code de la table :
///   `https://…/?c=<entreprise>&r=<établissement>&t=<table>`
/// Sans paramètre t, la commande est « à emporter ».
/// Avec `mode=kiosk`, l'application devient une borne de commande ;
/// avec `mode=display`, l'écran public des numéros ;
/// avec `mode=menu`, le tableau du menu qui défile (`&s=` secondes par page).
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
      // Thème commun : fond vert et bleu, aperçus encadrés de jaune.
      theme: restoTheme(),
      builder: (context, child) => RestoBackground(child: child ?? const SizedBox.shrink()),
      home: _home(),
      ),
    );
  }

  Widget _home() {
    // Appli téléphone ouverte sans lien : accueil avec le scan du QR code.
    if (isNativeApp && (params['c'] == null || params['r'] == null)) {
      return const LanguageGate(child: NativeHomePage());
    }
    return restaurantScreen(params, askLanguage: askLanguage);
  }
}

/// Écran d'un établissement selon le lien : menu (table ou à emporter),
/// borne, écran public ou tableau du menu ; sans établissement, la galaxie.
Widget restaurantScreen(Map<String, String> params, {bool askLanguage = true}) {
  final companyId = params['c'];
  final restaurantId = params['r'];
  if (companyId == null || restaurantId == null) {
    // Sans établissement : la galaxie partenaire si la plateforme l'a activée.
    return StreamBuilder<bool>(
      stream: galaxyEnabled(),
      builder: (context, s) => s.data == true
          ? const GalaxyPage(standalone: true)
          : _scanMessage(),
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
  // Tableau du menu (télévision, vitrine) : ?mode=menu
  if (params['mode'] == 'menu') {
    return MenuBoardPage(
      restaurantRef: restaurantRef,
      secondsPerPage: int.tryParse(params['s'] ?? '') ?? 10,
    );
  }
  // Borne de commande : ?mode=kiosk
  if (params['mode'] == 'kiosk') {
    return KioskPage(restaurantRef: restaurantRef);
  }
  final page = ClientOrderingPage(restaurantRef: restaurantRef, tableLabel: params['t']);
  // Premier passage : le client choisit sa langue (sinon celle du pays).
  return askLanguage ? LanguageGate(child: page) : page;
}

Widget _scanMessage() => Scaffold(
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

class ClientOrderingPage extends StatefulWidget {
  const ClientOrderingPage({super.key, required this.restaurantRef, this.tableLabel});
  final DocumentReference<Map<String, dynamic>> restaurantRef;
  final String? tableLabel;

  @override
  State<ClientOrderingPage> createState() => _ClientOrderingPageState();
}

class _ClientOrderingPageState extends State<ClientOrderingPage> {
  String? _orderId;
  final Stream<bool> _galaxy = galaxyEnabled();

  @override
  Widget build(BuildContext context) {
    final orderId = _orderId;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(alignment: WrapAlignment.end, crossAxisAlignment: WrapCrossAlignment.center, children: [
              // Appli téléphone : retour à l'accueil (scan du QR code).
              if (Navigator.of(context).canPop())
                IconButton(
                  tooltip: tr('Retour'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              // Galaxie partenaire : tous les restaurants de la plateforme.
              StreamBuilder<bool>(
                stream: _galaxy,
                builder: (context, g) => g.data == true
                    ? TextButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                          builder: (_) => GalaxyPage(
                            currentCompanyId: widget.restaurantRef.parent.parent!.id,
                            currentRestaurantId: widget.restaurantRef.id,
                          ),
                        )),
                        icon: const Icon(Icons.travel_explore),
                        label: Text(tr('Restaurants partenaires')),
                      )
                    : const SizedBox.shrink(),
              ),
              // Compte client : connexion, coupons, parrainage, historique.
              TextButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => CustomerAccountPage(restaurantRef: widget.restaurantRef),
                  ));
                  if (mounted) setState(() {});
                },
                icon: Icon(hasCustomerAccount ? Icons.account_circle : Icons.person_outline),
                label: Text(hasCustomerAccount ? tr('Mon compte') : tr('Se connecter')),
              ),
              const LanguageButton(),
            ]),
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
                      // Codes promo réservés aux clients connectés avec un compte.
                      coupons: CouponSupport(
                        hasAccount: () => hasCustomerAccount,
                        onSignIn: () async {
                          await openCustomerSignIn(context, widget.restaurantRef.parent.parent!.id);
                          if (mounted) setState(() {});
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
