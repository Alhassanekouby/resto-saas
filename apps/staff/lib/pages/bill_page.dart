import 'package:material_ui/material_ui.dart';
import 'package:resto_core/resto_core.dart';

import '../services/platform_actions.dart';

int _int(Object? v) => v is num ? v.toInt() : 0;

/// Addition à présenter au client avant le paiement, avec suggestions de
/// pourboire. Ce n'est pas le ticket de caisse (émis une fois la commande soldée).
class BillPage extends StatelessWidget {
  const BillPage({super.key, required this.bill});
  final Map<String, dynamic> bill;

  @override
  Widget build(BuildContext context) {
    final b = bill;
    final seller = Map<String, dynamic>.from((b['seller'] as Map?) ?? const {});
    final currency = '${b['currency'] ?? ''}';
    String m(Object? v) => formatMoney(_int(v), currency);
    final mono = Theme.of(context).textTheme.bodyMedium?.copyWith(fontFamily: 'monospace', height: 1.4);
    Widget row(String left, String right, {bool bold = false}) => Row(children: [
          Expanded(child: Text(left, style: bold ? mono?.copyWith(fontWeight: FontWeight.bold) : mono)),
          Text(right, style: bold ? mono?.copyWith(fontWeight: FontWeight.bold) : mono),
        ]);
    final issued = DateTime.tryParse('${b['issuedAt']}')?.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final date = issued == null
        ? ''
        : '${two(issued.day)}/${two(issued.month)}/${issued.year} ${two(issued.hour)}:${two(issued.minute)}';
    final suggestions = (b['tipSuggestions'] as List? ?? const []).cast<Map>();

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Addition')),
        actions: [
          TextButton.icon(
            onPressed: () => printPage(context),
            icon: const Icon(Icons.print),
            label: Text(tr('Imprimer')),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            width: 360,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black26)),
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.black),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${seller['commercialName'] ?? ''}', textAlign: TextAlign.center,
                    style: mono?.copyWith(fontSize: 18, fontWeight: FontWeight.bold)),
                if (seller['establishment'] != null)
                  Text('${seller['establishment']}', textAlign: TextAlign.center, style: mono),
                if (seller['address'] != null) Text('${seller['address']}', textAlign: TextAlign.center, style: mono),
                if (seller['phone'] != null)
                  Text(tr('Tél. {0}', [seller['phone']]), textAlign: TextAlign.center, style: mono),
                const Divider(color: Colors.black54),
                Text(tr('ADDITION'), textAlign: TextAlign.center,
                    style: mono?.copyWith(fontSize: 16, fontWeight: FontWeight.bold, letterSpacing: 3)),
                row(tr('Commande'), tr('n° {0}', [b['orderNumber']])),
                if (b['tableLabel'] != null) row(tr('Table'), '${b['tableLabel']}'),
                if (b['customerName'] != null) row(tr('Client'), '${b['customerName']}'),
                row(tr('Date'), date),
                if (_int(b['billNumber']) > 1) row(tr('Addition n°'), '${b['billNumber']}'),
                const Divider(color: Colors.black54),
                for (final l in (b['lines'] as List? ?? const [])) ...[
                  row('${(l as Map)['quantity']} × ${l['name']}', m(l['lineTotal'])),
                  for (final opt in (l['options'] as List? ?? const [])) Text('   + $opt', style: mono),
                ],
                const Divider(color: Colors.black54),
                if (b['discount'] is Map) ...[
                  row(tr('Sous-total'), m(b['subtotal'])),
                  row(tr('Réduction (code {0})', [(b['discount'] as Map)['code']]),
                      '-${m((b['discount'] as Map)['amount'])}'),
                ],
                row(tr('Total TTC (repas)'), m(b['total'])),
                row(tr('dont TVA'), m(b['vatTotal'])),
                // Frais de service de la plateforme : inclus dans le total à payer.
                if (_int(b['platformFee']) > 0)
                  row(tr('Frais de service plateforme'), m(b['platformFee'])),
                const Divider(color: Colors.black54),
                row(tr('TOTAL À PAYER'), m(_int(b['grandTotal']) > 0 ? b['grandTotal'] : _int(b['total']) + _int(b['platformFee'])),
                    bold: true),
                if (_int(b['paid']) > 0 || _int(b['paidWithFees']) > 0) ...[
                  row(tr('Déjà payé'), m(_int(b['paidWithFees']) > 0 ? b['paidWithFees'] : b['paid'])),
                  row(tr('Reste à payer'), m(b['totalToPay']), bold: true),
                ],
                if (suggestions.isNotEmpty) ...[
                  const Divider(color: Colors.black54),
                  Text(tr('Pourboire (facultatif, non soumis à TVA)'), style: mono),
                  for (final s in suggestions)
                    row(tr('{0} % : +{1}', [s['percent'], m(s['tip'])]), tr('soit {0}', [m(s['total'])])),
                ],
                const SizedBox(height: 12),
                Text(tr('Ce document n\'est pas un ticket de caisse.'), textAlign: TextAlign.center,
                    style: mono?.copyWith(fontSize: 11)),
                Text(tr('Merci de votre visite !'), textAlign: TextAlign.center, style: mono),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
