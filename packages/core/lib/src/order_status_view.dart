import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import 'money.dart';
import 'order_chat.dart';
import 'online_payment.dart';
import 'i18n.dart';
import 'theme.dart';

/// Statuts de commande affichés aux clients et au personnel.
Map<String, String> get orderStatusLabels => {
  'new': tr('Reçue'),
  'accepted': tr('Acceptée'),
  'preparing': tr('En préparation'),
  'ready': tr('Prête'),
  'served': tr('Servie'),
  'completed': tr('Terminée'),
  'cancelled': tr('Annulée'),
};

/// Suivi en temps réel d'une commande par le client.
class OrderStatusView extends StatelessWidget {
  const OrderStatusView({super.key, required this.orderRef, this.onNewOrder});

  final DocumentReference<Map<String, dynamic>> orderRef;
  final VoidCallback? onNewOrder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: orderRef.snapshots(),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text(tr('Suivi indisponible : {0}', [snap.error])));
        }
        final o = snap.data?.data();
        if (o == null) return const Center(child: CircularProgressIndicator());

        final currency = '${o['currency'] ?? ''}';
        final fee = ((o['platformFee'] as num?) ?? 0).toInt();
        final lines = (o['lines'] as List? ?? const []).whereType<Map>().toList();
        final status = '${o['status']}';

        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(tr('Commande n°'), textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium),
                Text('${o['displayNumber']}', textAlign: TextAlign.center,
                    style: theme.textTheme.displayLarge),
                const SizedBox(height: 8),
                Center(
                  child: Chip(
                    label: Text(orderStatusLabels[status] ?? status,
                        style: theme.textTheme.titleMedium),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  status == 'ready'
                      ? tr('Votre commande est prête !')
                      : tr('Gardez cette page ouverte : elle se met à jour toute seule.'),
                  textAlign: TextAlign.center,
                ),
                // Tchat avec le restaurant (commande passée par le client).
                if (o['customerUid'] != null && o['channel'] != 'kiosk') ...[
                  const SizedBox(height: 12),
                  Center(
                    child: OrderChatButton(
                      orderRef: orderRef,
                      order: o,
                      side: 'customer',
                      title: tr('Commande n° {0}', [o['displayNumber']]),
                      label: tr('Écrire au restaurant'),
                    ),
                  ),
                ],
                const Divider(height: 32),
                for (final l in lines)
                  ListTile(
                    dense: true,
                    title: Text('${l['quantity']} × ${l['name']}'),
                    subtitle: (l['options'] as List? ?? const []).isEmpty
                        ? null
                        : Text((l['options'] as List)
                            .whereType<Map>()
                            .map((op) => '${op['name']}')
                            .join(', ')),
                    trailing: Text(formatMoney((l['lineTotal'] as num).toInt(), currency)),
                  ),
                const Divider(),
                if (o['discount'] is Map)
                  ListTile(
                    leading: const Icon(Icons.local_offer, color: RestoColors.promo),
                    title: Text(tr('Réduction (code {0})', [(o['discount'] as Map)['code']])),
                    trailing: Text('-${formatMoney(((o['discount'] as Map)['amount'] as num).toInt(), currency)}'),
                  ),
                ListTile(
                  title: Text(tr('Total TTC')),
                  trailing: Text(formatMoney((o['total'] as num).toInt(), currency),
                      style: fee > 0 ? null : theme.textTheme.titleLarge),
                ),
                Text(
                  tr('dont TVA : {0}', [formatMoney((o['vatTotal'] as num? ?? 0).toInt(), currency)]),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall,
                ),
                // Frais de service de la plateforme : collectés par le restaurant,
                // inclus dans le montant à payer.
                if (fee > 0) ...[
                  ListTile(
                    title: Text(tr('Frais de service plateforme')),
                    trailing: Text(formatMoney(fee, currency)),
                  ),
                  ListTile(
                    title: Text(tr('Montant à payer')),
                    trailing: Text(formatMoney((o['total'] as num).toInt() + fee, currency),
                        style: theme.textTheme.titleLarge),
                  ),
                ],
                // Paiement en ligne (mobile money ou carte), si le pays le permet.
                if (o['channel'] != 'kiosk') OnlinePaymentSection(orderRef: orderRef, order: o),
                if (onNewOrder != null) ...[
                  const SizedBox(height: 24),
                  OutlinedButton(
                    onPressed: onNewOrder,
                    child: Text(tr('Commander autre chose')),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
