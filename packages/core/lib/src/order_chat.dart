import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';

import 'i18n.dart';
import 'order_api.dart' show functionsRegion;
import 'theme.dart';

/// Tchat entre le restaurant et le client d'une commande.
/// Les messages sont chiffrés côté serveur : on les lit par les fonctions
/// listOrderMessages / sendOrderMessage, jamais directement dans Firestore.
/// L'en-tête de la commande (`chat.count`, non lus) déclenche le rechargement.

Map<String, String> _ids(DocumentReference<Map<String, dynamic>> orderRef) {
  final restaurant = orderRef.parent.parent!;
  return {
    'companyId': restaurant.parent.parent!.id,
    'restaurantId': restaurant.id,
    'orderId': orderRef.id,
  };
}

Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
  final r = await FirebaseFunctions.instanceFor(region: functionsRegion)
      .httpsCallable(name)
      .call(<String, dynamic>{...data, 'lang': appLanguage.value});
  return Map<String, dynamic>.from(r.data as Map);
}

/// Nombre de messages non lus pour un côté (« customer » ou « staff »).
int unreadMessages(Map<String, dynamic>? order, String side) {
  final chat = order?['chat'];
  if (chat is! Map) return 0;
  final v = chat[side == 'customer' ? 'unreadByCustomer' : 'unreadByStaff'];
  return v is num ? v.toInt() : 0;
}

/// Ouvre la conversation d'une commande dans une fenêtre.
Future<void> showOrderChat(BuildContext context, DocumentReference<Map<String, dynamic>> orderRef,
    {required String title}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.forum_outlined, color: RestoColors.green),
            title: Text(title, style: Theme.of(dialogContext).textTheme.titleLarge),
            subtitle: Text(tr('Messages chiffrés')),
            trailing: IconButton(
              tooltip: tr('Fermer'),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
          ),
          const Divider(height: 1),
          Expanded(child: OrderChatView(orderRef: orderRef)),
        ]),
      ),
    ),
  );
}

/// Bouton « Messages » avec le nombre de messages non lus.
class OrderChatButton extends StatelessWidget {
  const OrderChatButton({
    super.key,
    required this.orderRef,
    required this.order,
    required this.side,
    required this.title,
    this.label,
  });

  final DocumentReference<Map<String, dynamic>> orderRef;
  final Map<String, dynamic>? order;
  final String side;
  final String title;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final unread = unreadMessages(order, side);
    final icon = Badge(
      isLabelVisible: unread > 0,
      label: Text('$unread'),
      child: const Icon(Icons.forum_outlined),
    );
    final onPressed = () => showOrderChat(context, orderRef, title: title);
    if (label == null) {
      return IconButton(tooltip: tr('Messages'), onPressed: onPressed, icon: icon);
    }
    return OutlinedButton.icon(onPressed: onPressed, icon: icon, label: Text(label!));
  }
}

class OrderChatView extends StatefulWidget {
  const OrderChatView({super.key, required this.orderRef});
  final DocumentReference<Map<String, dynamic>> orderRef;

  @override
  State<OrderChatView> createState() => _OrderChatViewState();
}

class _OrderChatViewState extends State<OrderChatView> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _open = true;
  bool _loading = true;
  bool _sending = false;
  String? _error;
  int _seenCount = -1;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await _call('listOrderMessages', _ids(widget.orderRef));
      if (!mounted) return;
      setState(() {
        _messages = [for (final m in (r['messages'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
        _open = r['open'] != false;
        _loading = false;
        _error = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    } on FirebaseFunctionsException catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = e.message ?? e.code;
        });
      }
    }
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _call('sendOrderMessage', {..._ids(widget.orderRef), 'text': text});
      _text.clear();
      await _load();
    } on FirebaseFunctionsException catch (e) {
      if (mounted) setState(() => _error = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _time(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: widget.orderRef.snapshots(),
      builder: (context, snap) {
        // Nouveau message (en-tête de la commande) : rechargement.
        final chat = snap.data?.data()?['chat'];
        final count = chat is Map && chat['count'] is num ? (chat['count'] as num).toInt() : 0;
        if (snap.hasData && count != _seenCount) {
          _seenCount = count;
          WidgetsBinding.instance.addPostFrameCallback((_) => _load());
        }
        return Column(children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(tr('Aucun message. Posez votre question, l\'autre partie vous répondra ici.'),
                              textAlign: TextAlign.center),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(12),
                        itemCount: _messages.length,
                        itemBuilder: (context, i) {
                          final m = _messages[i];
                          final mine = m['mine'] == true;
                          final who = mine
                              ? tr('Vous')
                              : m['from'] == 'staff'
                                  ? tr('Restaurant')
                                  : ('${m['authorName'] ?? ''}'.isEmpty ? tr('Client') : '${m['authorName']}');
                          return Align(
                            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 360),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: mine ? RestoColors.green.withValues(alpha: 0.12) : Colors.white,
                                border: Border.all(color: mine ? RestoColors.green : RestoColors.yellow, width: 2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('$who · ${_time((m['at'] as num?)?.toInt() ?? 0)}',
                                    style: theme.textTheme.labelSmall),
                                const SizedBox(height: 2),
                                SelectableText('${m['text'] ?? ''}', style: theme.textTheme.bodyLarge),
                              ]),
                            ),
                          );
                        },
                      ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(8),
            child: _open
                ? Row(children: [
                    Expanded(
                      child: TextField(
                        controller: _text,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: 1000,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(hintText: tr('Votre message'), counterText: ''),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: tr('Envoyer'),
                      onPressed: _sending ? null : _send,
                      icon: _sending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send),
                    ),
                  ])
                : Text(tr('La conversation de cette commande est close.')),
          ),
        ]);
      },
    );
  }
}
