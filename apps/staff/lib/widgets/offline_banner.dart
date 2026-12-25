import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/offline_queue.dart';

/// O1 — Bandeau de connexion et liste des commandes en attente d'envoi.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final queue = LocalOrderQueue.instance;
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final orders = queue.orders;
        if (queue.isOnline && orders.isEmpty) return const SizedBox.shrink();
        final theme = Theme.of(context);
        return Material(
          color: queue.isOnline ? theme.colorScheme.secondaryContainer : Colors.orange.shade100,
          child: ExpansionTile(
            leading: Icon(queue.isOnline ? Icons.cloud_upload : Icons.cloud_off),
            title: Text(queue.isOnline
                ? tr('{0} commande(s) en cours d\'envoi', [queue.pendingCount])
                : tr('Hors ligne : les commandes sont gardées sur cet appareil')),
            subtitle: Text(orders.isEmpty
                ? tr('Elles partiront en cuisine dès le retour de la connexion.')
                : tr('{0} commande(s) en attente, {1} refusée(s).', [orders.length, orders.where((o) => o.failed).length])),
            trailing: queue.isOnline && queue.pendingCount > 0
                ? TextButton(onPressed: queue.flush, child: Text(tr('Envoyer maintenant')))
                : null,
            children: [
              for (final o in orders)
                ListTile(
                  dense: true,
                  leading: Icon(o.failed ? Icons.error_outline : Icons.schedule,
                      color: o.failed ? Colors.red : null),
                  title: Text('${o.label} · ${formatMoney(o.total, o.currency)}'),
                  subtitle: Text(o.failed
                      ? tr('Refusée : {0}', [o.error])
                      : tr('Prise à {0}:{1}', [o.createdAt.hour.toString().padLeft(2, '0'), o.createdAt.minute.toString().padLeft(2, '0')])),
                  trailing: o.failed
                      ? IconButton(
                          tooltip: tr('Retirer de la liste'),
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => queue.remove(o),
                        )
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }
}
