import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import 'cashier_page.dart' show paymentMethodLabels;
import '../services/platform_actions.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;

/// $2 — Ticket de caisse, tel qu'émis par le serveur (contenu figé).
class ReceiptPage extends StatelessWidget {
  const ReceiptPage({super.key, required this.receiptRef});
  final DocumentReference<Map<String, dynamic>> receiptRef;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Ticket de caisse')),
        actions: [
          TextButton.icon(
            onPressed: () => printPage(context),
            icon: const Icon(Icons.print),
            label: Text(tr('Imprimer')),
          ),
        ],
      ),
      body: FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: receiptRef.get(),
        builder: (context, s) {
          if (s.hasError) return Center(child: Text(tr('Erreur : {0}', [s.error])));
          final r = s.data?.data();
          if (r == null) {
            return Center(
                child: s.hasData
                    ? Text(tr('Ticket introuvable.'))
                    : const CircularProgressIndicator());
          }
          final seller = Map<String, dynamic>.from((r['seller'] as Map?) ?? const {});
          final currency = (r['currency'] as String?) ?? '';
          String m(Object? v) => formatMoney(_int(v), currency);
          final mono = Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(fontFamily: 'monospace', height: 1.4);

          Widget row(String left, String right, {bool bold = false}) => Row(children: [
                Expanded(child: Text(left, style: mono)),
                Text(right,
                    style: bold ? mono?.copyWith(fontWeight: FontWeight.bold) : mono),
              ]);

          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Container(
                width: 360,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.black26),
                ),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.black),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${seller['commercialName'] ?? seller['legalName']}',
                          textAlign: TextAlign.center,
                          style: mono?.copyWith(fontSize: 18, fontWeight: FontWeight.bold)),
                      Text('${seller['legalName']}', textAlign: TextAlign.center, style: mono),
                      Text('${seller['establishment']}', textAlign: TextAlign.center, style: mono),
                      if (seller['address'] != null)
                        Text('${seller['address']}', textAlign: TextAlign.center, style: mono),
                      if (seller['phone'] != null)
                        Text(tr('Tél. {0}', [seller['phone']]), textAlign: TextAlign.center, style: mono),
                      Text('${seller['taxIdLabel']} : ${seller['taxId']}',
                          textAlign: TextAlign.center, style: mono),
                      Text('${seller['registryLabel'] ?? 'RCCM'} : ${seller['rccm']}', textAlign: TextAlign.center, style: mono),
                      const Divider(color: Colors.black54),
                      row(tr('Ticket n°'), '${r['number']}', bold: true),
                      row(tr('Date'), _date('${r['issuedAt']}')),
                      row(tr('Commande'), tr('n° {0}', [r['orderNumber']])),
                      if (r['tableLabel'] != null) row(tr('Table'), '${r['tableLabel']}'),
                      const Divider(color: Colors.black54),
                      for (final l in (r['lines'] as List? ?? const [])) ...[
                        row('${(l as Map)['quantity']} × ${l['name']}', m(l['lineTotal'])),
                        for (final opt in (l['options'] as List? ?? const []))
                          Text('   + $opt', style: mono),
                      ],
                      if (r['discount'] is Map) ...[
                        row(tr('Sous-total'), m(r['subtotal'])),
                        row(tr('Réduction (code {0})', [(r['discount'] as Map)['code']]),
                            '-${m((r['discount'] as Map)['amount'])}'),
                      ],
                      const Divider(color: Colors.black54),
                      for (final v in (r['vatBreakdown'] as List? ?? const []))
                        row(
                          tr('TVA {0} % sur {1}', [(_int((v as Map)['basisPoints']) / 100).toStringAsFixed(_int(v['basisPoints']) % 100 == 0 ? 0 : 2), m(v['base'])]),
                          m(v['vat']),
                        ),
                      row(tr('Total TVA'), m(r['vatTotal'])),
                      row('TOTAL TTC', m(r['total']), bold: true),
                      const Divider(color: Colors.black54),
                      for (final p in (r['payments'] as List? ?? const []))
                        row(paymentMethodLabels[(p as Map)['method']] ?? '${p['method']}',
                            m(_int(p['amount']) + _int(p['tip']) + _int(p['fee']))),
                      // Pourboire : hors total TTC et hors TVA.
                      if (_int(r['tipTotal']) > 0) row(tr('dont pourboire'), m(r['tipTotal'])),
                      // Commission de la plateforme : hors TVA, perçue pour le compte de l'éditeur.
                      if (_int(r['platformFee']) > 0) row(tr('dont frais de service plateforme'), m(r['platformFee'])),
                      if (_int(r['tipTotal']) > 0 || _int(r['platformFee']) > 0)
                        row(tr('Total payé'), m(r['totalPaid']), bold: true),
                      if (_int(r['platformFee']) > 0)
                        Text(tr('Frais de service perçus pour le compte de l\'éditeur de la plateforme.'),
                            textAlign: TextAlign.center, style: mono?.copyWith(fontSize: 10)),
                      if (_int(r['change']) > 0) row(tr('Monnaie rendue'), m(r['change'])),
                      const SizedBox(height: 12),
                      Text(tr('Merci de votre visite !'), textAlign: TextAlign.center, style: mono),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _date(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }
}
