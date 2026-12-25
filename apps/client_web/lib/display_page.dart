import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';
import 'package:web/web.dart' as web;

import 'chime.dart';

/// P1 — Écran public de la salle (scénario 11).
/// Affiche uniquement les numéros : ni nom, ni montant, ni détail.
class DisplayPage extends StatefulWidget {
  const DisplayPage({super.key, required this.restaurantRef});
  final DocumentReference<Map<String, dynamic>> restaurantRef;

  @override
  State<DisplayPage> createState() => _DisplayPageState();
}

class _DisplayPageState extends State<DisplayPage> {
  /// Une commande prête reste affichée 30 minutes au maximum.
  static const readyVisibleFor = Duration(minutes: 30);

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _board =
      widget.restaurantRef.collection('public_board').snapshots();
  late final Future<DocumentSnapshot<Map<String, dynamic>>> _restaurant =
      widget.restaurantRef.get();

  // Les navigateurs bloquent le son tant que personne n'a touché la page :
  // un clic sur « Activer le son » au démarrage de l'écran suffit.
  bool _soundOn = false;
  final Set<String> _knownReady = {};
  final Set<String> _highlighted = {};
  bool _firstSnapshot = true;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    // Fait disparaître les numéros prêts depuis plus de 30 minutes.
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _chime() {
    if (!_soundOn) return;
    web.HTMLAudioElement()
      ..src = chimeDataUri
      ..play();
  }

  /// Repère les numéros qui viennent de passer « prêts ».
  void _detectNewlyReady(List<QueryDocumentSnapshot<Map<String, dynamic>>> ready) {
    final ids = ready.map((d) => d.id).toSet();
    final fresh = ids.difference(_knownReady);
    _knownReady
      ..clear()
      ..addAll(ids);
    if (_firstSnapshot) {
      _firstSnapshot = false;
      return; // pas de sonnerie pour ce qui était déjà prêt à l'ouverture
    }
    if (fresh.isEmpty) return;
    _chime();
    // Mise en évidence pendant 10 secondes.
    Future.microtask(() {
      if (!mounted) return;
      setState(() => _highlighted.addAll(fresh));
      Timer(const Duration(seconds: 10), () {
        if (mounted) setState(() => _highlighted.removeAll(fresh));
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFF0E2A22),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _board,
          builder: (context, s) {
            if (s.hasError) {
              return Center(child: Text(tr('Écran indisponible : {0}', [s.error]),
                  style: const TextStyle(color: Colors.white)));
            }
            if (!s.hasData) return const Center(child: CircularProgressIndicator());

            final now = DateTime.now();
            final docs = s.data!.docs;
            // Garde-fou : une commande jamais terminée ne reste pas affichée
            // au-delà de 6 heures (par exemple d'un service à l'autre).
            final preparing = docs.where((d) {
              if (d.data()['status'] != 'preparing') return false;
              final at = (d.data()['updatedAt'] as Timestamp?)?.toDate();
              return at == null || now.difference(at) < const Duration(hours: 6);
            }).toList()
              ..sort((a, b) => '${a.data()['displayNumber']}'.compareTo('${b.data()['displayNumber']}'));
            final ready = docs.where((d) {
              if (d.data()['status'] != 'ready') return false;
              final at = (d.data()['readyAt'] as Timestamp?)?.toDate();
              return at == null || now.difference(at) < readyVisibleFor;
            }).toList()
              ..sort((a, b) {
                // Les plus récentes en premier.
                final ta = (a.data()['readyAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                final tb = (b.data()['readyAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
                return tb.compareTo(ta);
              });
            _detectNewlyReady(ready);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
                  child: Row(
                    children: [
                      FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                        future: _restaurant,
                        builder: (context, r) => Text(
                          '${r.data?.data()?['name'] ?? ''}',
                          style: theme.textTheme.headlineMedium?.copyWith(color: Colors.white),
                        ),
                      ),
                      const Spacer(),
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: Colors.white70),
                        onPressed: () {
                          setState(() => _soundOn = !_soundOn);
                          if (_soundOn) _chime(); // test du son
                        },
                        icon: Icon(_soundOn ? Icons.volume_up : Icons.volume_off),
                        label: Text(_soundOn ? tr('Son activé') : tr('Activer le son')),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _column(context, tr('En préparation'), preparing,
                            const Color(0xFF1E4D3F), Colors.white70),
                      ),
                      Expanded(
                        child: _column(context, tr('Prêtes'), ready,
                            const Color(0xFF2E7D32), Colors.white),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _column(BuildContext context, String title,
      List<QueryDocumentSnapshot<Map<String, dynamic>>> items, Color bg, Color fg) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, textAlign: TextAlign.center,
              style: theme.textTheme.displaySmall?.copyWith(color: fg, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 24,
              runSpacing: 24,
              children: [
                for (final d in items)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 400),
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
                    decoration: BoxDecoration(
                      color: _highlighted.contains(d.id) ? Colors.amber : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${d.data()['displayNumber']}',
                      style: theme.textTheme.displayLarge?.copyWith(
                        color: _highlighted.contains(d.id) ? Colors.black : fg,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
