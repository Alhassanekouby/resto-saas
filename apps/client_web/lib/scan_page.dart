import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:resto_core/resto_core.dart';

import 'navigation.dart';

/// Appli téléphone : scan du QR code posé sur la table (ou affiché par le
/// restaurant). Renvoie les paramètres de l'établissement lus dans le lien.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  bool _done = false;
  DateTime _lastWarning = DateTime(2000);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final code in capture.barcodes) {
      final raw = code.rawValue;
      if (raw == null) continue;
      final params = parseRestaurantLink(raw);
      if (params != null) {
        _done = true;
        Navigator.of(context).pop(params);
        return;
      }
    }
    // QR code d'un autre service : message, au plus toutes les 3 secondes.
    final now = DateTime.now();
    if (now.difference(_lastWarning).inSeconds >= 3) {
      _lastWarning = now;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(tr('Ce QR code n\'est pas celui d\'un restaurant partenaire.')),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Scanner le QR code'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Placez le QR code de votre table dans le cadre.'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Expanded(
              child: DoubleFrame(
                expand: true,
                child: MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        tr('Caméra indisponible. Autorisez l\'accès à la caméra dans les réglages du téléphone.'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _controller.toggleTorch(),
              icon: const Icon(Icons.flashlight_on),
              label: Text(tr('Lampe')),
            ),
          ],
        ),
      ),
    );
  }
}
