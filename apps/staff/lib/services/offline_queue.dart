import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'prefs.dart';

/// O1 — File d'attente des commandes prises sans connexion.
/// Les commandes sont gardées sur l'appareil (navigateur ou téléphone) :
/// elles survivent à un rechargement ou à un redémarrage de l'application. Dès que la connexion revient,
/// elles partent en cuisine, dans l'ordre où elles ont été prises.
class LocalOrderQueue extends ChangeNotifier implements OrderQueue {
  LocalOrderQueue._();
  static final LocalOrderQueue instance = LocalOrderQueue._();

  static const _storageKey = 'resto.pendingOrders';

  final List<PendingOrder> _orders = [];
  final StreamController<String> _messages = StreamController<String>.broadcast();
  Timer? _timer;
  bool _online = true;
  bool _flushing = false;

  List<PendingOrder> get orders => List.unmodifiable(_orders);
  int get pendingCount => _orders.where((o) => !o.failed).length;

  /// Messages à afficher (commande envoyée, commande refusée…).
  Stream<String> get messages => _messages.stream;

  @override
  bool get isOnline => _online;

  void start() {
    _load();
    final connectivity = Connectivity();
    connectivity.checkConnectivity().then(_onConnectivity);
    connectivity.onConnectivityChanged.listen(_onConnectivity);
    // Nouvel essai régulier : le réseau peut être présent sans internet.
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (_online && pendingCount > 0) flush();
    });
  }

  void _onConnectivity(List<ConnectivityResult> results) {
    final now = results.any((r) => r != ConnectivityResult.none);
    if (now != _online) {
      _online = now;
      notifyListeners();
    }
    if (_online && pendingCount > 0) flush();
  }

  void _load() {
    try {
      final raw = Prefs.get(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw) as List;
      _orders
        ..clear()
        ..addAll(list.map((e) => PendingOrder.fromJson(Map<String, dynamic>.from(e as Map))));
      notifyListeners();
    } catch (_) {
      // Données illisibles : on repart d'une file vide plutôt que de bloquer l'écran.
    }
  }

  void _save() {
    Prefs.set(_storageKey, jsonEncode([for (final o in _orders) o.toJson()]));
  }

  @override
  Future<void> enqueue(PendingOrder order) async {
    if (_orders.any((o) => o.id == order.id)) return;
    _orders.add(order);
    _save();
    notifyListeners();
  }

  /// Envoie les commandes en attente. S'arrête à la première coupure réseau.
  Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      for (final order in [..._orders]) {
        if (order.failed) continue;
        try {
          final result = await sendOrderPayload(order.payload);
          _orders.removeWhere((o) => o.id == order.id);
          _messages.add(tr('Commande hors ligne envoyée : n° {0} ({1}).', [result.displayNumber, order.label]));
        } on OrderException catch (e) {
          if (e.isNetworkError) break;
          // Refus définitif (prix modifiés, produit retiré…) : on la garde
          // visible pour que le serveur la reprenne avec le client.
          order.error = e.message;
          _messages.add(tr('Commande refusée : {0}. {1}', [order.label, e.message]));
        }
        _save();
        notifyListeners();
      }
    } finally {
      _flushing = false;
    }
  }

  void remove(PendingOrder order) {
    _orders.removeWhere((o) => o.id == order.id);
    _save();
    notifyListeners();
  }
}
