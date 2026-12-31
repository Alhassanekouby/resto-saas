import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/platform_actions.dart';
import '../services/session.dart';
import '../widgets/accessible_restaurants.dart';

/// Messages des clients : onglet « Messages » (toutes les conversations des
/// commandes) et alerte dès qu'un client écrit (bandeau dans l'application,
/// notification du navigateur si elle est autorisée, son bref).

/// Nombre total de messages non lus (badge de l'onglet).
final unreadCustomerMessages = ValueNotifier<int>(0);

String _when(Object? at) {
  if (at is! Timestamp) return '';
  final t = at.toDate().toLocal();
  final now = DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(t.hour)}:${two(t.minute)}';
  if (t.year == now.year && t.month == now.month && t.day == now.day) return time;
  return '${two(t.day)}/${two(t.month)} $time';
}

String _title(Map<String, dynamic> o) =>
    tr('Commande n° {0} · {1}', [o['displayNumber'], o['customerName'] ?? tr('Client')]);

/// Établissements visibles par l'utilisateur (sans écran d'attente).
Future<List<DocumentReference<Map<String, dynamic>>>> _restaurantRefs(
    Session session, DocumentReference<Map<String, dynamic>> company) async {
  if (session.canManageCompany) {
    final snap = await company.collection('restaurants').get();
    return [for (final d in snap.docs) d.reference];
  }
  return [for (final id in session.restaurantIds) company.collection('restaurants').doc(id)];
}

/// Surveille les messages non lus et alerte le personnel quand un client écrit.
class CustomerMessageWatcher extends StatefulWidget {
  const CustomerMessageWatcher({super.key, required this.session, required this.company, required this.child});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;
  final Widget child;

  @override
  State<CustomerMessageWatcher> createState() => _CustomerMessageWatcherState();
}

class _CustomerMessageWatcherState extends State<CustomerMessageWatcher> {
  final _subs = <StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>[];
  final _unreadByRestaurant = <String, int>{};

  /// Dernier nombre de messages vu par commande (pour ne signaler que les nouveaux).
  final _seen = <String, int>{};
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    requestNotificationPermission();
    _start();
  }

  Future<void> _start() async {
    final refs = await _restaurantRefs(widget.session, widget.company);
    if (!mounted) return;
    for (final r in refs) {
      _subs.add(r
          .collection('orders')
          .where('chat.unreadByStaff', isGreaterThan: 0)
          .snapshots()
          .listen((snap) => _onSnapshot(r.id, snap), onError: (_) {}));
    }
    // Les messages déjà non lus à l'ouverture ne déclenchent pas d'alerte.
    Future<void>.delayed(const Duration(seconds: 3), () => _ready = true);
  }

  void _onSnapshot(String restaurantId, QuerySnapshot<Map<String, dynamic>> snap) {
    var total = 0;
    for (final d in snap.docs) {
      final o = d.data();
      total += unreadMessages(o, 'staff');
      final chat = o['chat'];
      final count = chat is Map && chat['count'] is num ? (chat['count'] as num).toInt() : 0;
      final before = _seen[d.reference.path];
      _seen[d.reference.path] = count;
      final fromCustomer = chat is Map && chat['lastFrom'] == 'customer';
      if (_ready && fromCustomer && (before == null || count > before)) _alert(d.reference, o);
    }
    _unreadByRestaurant[restaurantId] = total;
    unreadCustomerMessages.value = _unreadByRestaurant.values.fold<int>(0, (a, b) => a + b);
  }

  void _alert(DocumentReference<Map<String, dynamic>> ref, Map<String, dynamic> o) {
    final title = tr('Nouveau message d\'un client');
    final body = _title(o);
    SystemSound.play(SystemSoundType.alert);
    showSystemNotification(title, body);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      duration: const Duration(seconds: 8),
      content: Row(children: [
        const Icon(Icons.forum, color: Colors.white),
        const SizedBox(width: 12),
        Expanded(child: Text('$title — $body')),
      ]),
      action: SnackBarAction(
        label: tr('Ouvrir'),
        onPressed: () => showOrderChat(context, ref, title: body),
      ),
    ));
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Onglet « Messages » : conversations avec les clients, les non lues d'abord.
class MessagesTab extends StatefulWidget {
  const MessagesTab({super.key, required this.session, required this.company});
  final Session session;
  final DocumentReference<Map<String, dynamic>> company;

  @override
  State<MessagesTab> createState() => _MessagesTabState();
}

class _MessagesTabState extends State<MessagesTab> {
  bool _unreadOnly = false;

  @override
  Widget build(BuildContext context) {
    return AccessibleRestaurants(
      session: widget.session,
      company: widget.company,
      builder: (context, restaurants) {
        if (restaurants.isEmpty) return Center(child: Text(tr('Aucun établissement.')));
        return ListView(padding: const EdgeInsets.all(16), children: [
          FramedCard(
            child: Row(children: [
              const Icon(Icons.forum_outlined, color: RestoColors.green),
              const SizedBox(width: 12),
              Expanded(
                child: Text(tr('Messages des clients sur leurs commandes (7 jours après la commande). Messages chiffrés.')),
              ),
              FilterChip(
                label: Text(tr('Non lus seulement')),
                selected: _unreadOnly,
                onSelected: (v) => setState(() => _unreadOnly = v),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          for (final r in restaurants)
            _RestaurantConversations(
              restaurant: r,
              showName: restaurants.length > 1,
              unreadOnly: _unreadOnly,
            ),
        ]);
      },
    );
  }
}

class _RestaurantConversations extends StatefulWidget {
  const _RestaurantConversations({required this.restaurant, required this.showName, required this.unreadOnly});
  final RestaurantDoc restaurant;
  final bool showName;
  final bool unreadOnly;

  @override
  State<_RestaurantConversations> createState() => _RestaurantConversationsState();
}

class _RestaurantConversationsState extends State<_RestaurantConversations> {
  // Commandes qui ont une conversation, la plus récente en premier.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream = widget.restaurant.reference
      .collection('orders')
      .orderBy('chat.lastAt', descending: true)
      .limit(100)
      .snapshots();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, s) {
        if (s.hasError) return Text(tr('Erreur : {0}', [s.error]));
        if (!s.hasData) return const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator());
        final unread = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        final read = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        for (final d in s.data!.docs) {
          (unreadMessages(d.data(), 'staff') > 0 ? unread : read).add(d);
        }
        final unreadBox = _box(
          tr('Non lus ({0})', [unread.length]),
          Icons.mark_chat_unread,
          RestoColors.orange,
          unread,
          tr('Aucun message non lu.'),
        );
        final readBox = _box(
          tr('Lus ({0})', [read.length]),
          Icons.mark_chat_read,
          RestoColors.green,
          read,
          tr('Aucune conversation lue.'),
        );
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.showName)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
              child: Text('${widget.restaurant.data()?['name'] ?? ''}', style: theme.textTheme.titleMedium),
            ),
          if (widget.unreadOnly)
            unreadBox
          else
            LayoutBuilder(builder: (context, box) {
              // Écran large : non lus et lus côte à côte ; sinon l'un sous l'autre.
              if (box.maxWidth >= 900) {
                return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: unreadBox),
                  const SizedBox(width: 12),
                  Expanded(child: readBox),
                ]);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                unreadBox,
                const SizedBox(height: 12),
                readBox,
              ]);
            }),
          const SizedBox(height: 12),
        ]);
      },
    );
  }

  /// Encadré épais jaune + orange (non lus) ou jaune + vert (lus).
  Widget _box(
    String title,
    IconData icon,
    Color color,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String empty,
  ) {
    return DoubleFrame(
      inner: color,
      title: title,
      icon: icon,
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (docs.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(empty)),
        for (final d in docs) _tile(context, d),
      ]),
    );
  }

  Widget _tile(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final o = d.data();
    final chat = (o['chat'] as Map?) ?? const {};
    final unread = unreadMessages(o, 'staff');
    final fromCustomer = chat['lastFrom'] == 'customer';
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: unread > 0 ? RestoColors.orange : RestoColors.backgroundGreen, width: 2),
      ),
      child: ListTile(
        leading: Badge(
          isLabelVisible: unread > 0,
          label: Text('$unread'),
          child: Icon(fromCustomer ? Icons.mark_chat_unread_outlined : Icons.chat_bubble_outline,
              color: unread > 0 ? RestoColors.orange : RestoColors.green),
        ),
        title: Text(_title(o), style: unread > 0 ? const TextStyle(fontWeight: FontWeight.bold) : null),
        subtitle: Text([
          fromCustomer ? tr('Dernier message : client') : tr('Dernier message : restaurant'),
          tr('{0} message(s)', [chat['count'] ?? 0]),
          _when(chat['lastAt']),
        ].join(' · ')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => showOrderChat(context, d.reference, title: _title(o)),
      ),
    );
  }
}
