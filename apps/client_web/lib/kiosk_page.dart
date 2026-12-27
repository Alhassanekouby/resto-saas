import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

/// C5 — Borne de commande en libre-service (scénario 5).
/// Accueil → choix sur place / à emporter → commande → numéro → accueil.
/// Sans activité pendant 60 secondes, la borne revient à l'accueil
/// et le panier est vidé.
class KioskPage extends StatefulWidget {
  const KioskPage({super.key, required this.restaurantRef});
  final DocumentReference<Map<String, dynamic>> restaurantRef;

  @override
  State<KioskPage> createState() => _KioskPageState();
}

enum _Step { welcome, ordering, done }

class _KioskPageState extends State<KioskPage> {
  static const idleTimeout = Duration(seconds: 60);
  static const doneDisplay = Duration(seconds: 15);

  _Step _step = _Step.welcome;
  String _orderType = 'dine_in';
  OrderResult? _result;
  Timer? _timer;
  int _session = 0; // change à chaque client : repart d'un panier vide

  /// Langue de la borne : chaque client peut changer, la borne y revient ensuite.
  final String _defaultLanguage = appLanguage.value;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    final delay = _step == _Step.done ? doneDisplay : idleTimeout;
    if (_step != _Step.welcome) {
      _timer = Timer(delay, _backToWelcome);
    }
  }

  void _backToWelcome() {
    if (!mounted) return;
    setState(() {
      _step = _Step.welcome;
      _result = null;
      _session++;
    });
    _timer?.cancel();
    appLanguage.value = _defaultLanguage;
  }

  void _start(String orderType) {
    setState(() {
      _orderType = orderType;
      _step = _Step.ordering;
    });
    _restartTimer();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Toute interaction relance le minuteur d'inactivité.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _restartTimer(),
      child: Scaffold(
        body: SafeArea(
          child: switch (_step) {
            _Step.welcome => Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: FramedCard(
                  borderWidth: 6,
                  padding: const EdgeInsets.all(32),
                  child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LanguageButton(remember: false),
                    const SizedBox(height: 16),
                    Text(tr('Bienvenue'), style: theme.textTheme.displayMedium),
                    const SizedBox(height: 8),
                    Text(tr('Touchez l\'écran pour commander'), style: theme.textTheme.titleLarge),
                    const SizedBox(height: 48),
                    Wrap(
                      spacing: 32,
                      runSpacing: 24,
                      alignment: WrapAlignment.center,
                      children: [
                        _bigChoice(context, Icons.restaurant, tr('Sur place'), () => _start('dine_in')),
                        _bigChoice(context, Icons.takeout_dining, tr('À emporter'), () => _start('takeaway')),
                      ],
                    ),
                  ],
                ),
                ),
                ),
              ),
            _Step.ordering => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _backToWelcome,
                      icon: const Icon(Icons.close),
                      label: Text(tr('Annuler ma commande')),
                    ),
                  ),
                  Expanded(
                    child: OrderingView(
                      key: ValueKey(_session),
                      restaurantRef: widget.restaurantRef,
                      channel: 'kiosk',
                      orderType: _orderType,
                      onOrderPlaced: (result) {
                        setState(() {
                          _result = result;
                          _step = _Step.done;
                        });
                        _restartTimer();
                      },
                    ),
                  ),
                ],
              ),
            _Step.done => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(tr('Merci !'), style: theme.textTheme.displayMedium),
                    const SizedBox(height: 16),
                    Text(tr('Votre numéro de commande')),
                    Text(_result?.displayNumber ?? '', style: theme.textTheme.displayLarge),
                    const SizedBox(height: 16),
                    Text(tr('Surveillez l\'écran : votre numéro s\'affichera quand ce sera prêt.'),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 32),
                    FilledButton(onPressed: _backToWelcome, child: Text(tr('Terminer'))),
                  ],
                ),
              ),
          },
        ),
      ),
    );
  }

  Widget _bigChoice(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    // Grands boutons très contrastés, faciles à toucher et à lire de loin.
    return SizedBox(
      width: 240,
      height: 200,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: RestoColors.green,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: RestoColors.yellow, width: 5),
          ),
        ),
        onPressed: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 64),
            const SizedBox(height: 12),
            Text(label,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
