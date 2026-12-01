import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../domain/invite_code.dart';

/// Geçerli bir davet QR kodu görünce kodu döndürüp kapanır.
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _done = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final code = InviteCode.parse(barcode.rawValue ?? '');
      if (code == null) continue;
      _done = true;
      Navigator.of(context).pop(code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
      title: const Text('Davet kodunu okut'),
    ),
    body: MobileScanner(
      onDetect: _onDetect,
      errorBuilder: (context, error) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            error.errorCode == MobileScannerErrorCode.permissionDenied
                ? 'Kamera izni yok. Ayarlardan izin ver ya da kodu elle yaz.'
                : 'Kamera açılamadı. Kodu elle yazabilirsin.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 17),
          ),
        ),
      ),
    ),
  );
}
