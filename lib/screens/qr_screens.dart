import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../qr.dart';
import '../theme.dart';

/// Bottom sheet showing the herd's join QR code.
void showHerdQr(BuildContext context, String code) {
  showModalBottomSheet(
    context: context,
    backgroundColor: HerdColors.paper,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Join this herd',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'Have them scan this in Herd Instinct.',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: HerdColors.grass, width: 4),
                ),
                child: QrImageView(
                  data: herdQrPayload(code),
                  size: math
                      .min(240, MediaQuery.of(context).size.width - 140)
                      .clamp(120, 240)
                      .toDouble(),
                  backgroundColor: Colors.white,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: HerdColors.ink,
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: HerdColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                code.toUpperCase(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
              const Text(
                'or type this code',
                style: TextStyle(color: Colors.black45),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Full-screen scanner. Pops with the herd code once a Herd Instinct QR is seen.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  bool _done = false;
  bool _wrong = false;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final code = parseHerdQr(b.rawValue);
      if (code != null) {
        _done = true;
        Navigator.of(context).pop(code);
        return;
      }
    }
    if (!_wrong) setState(() => _wrong = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: HerdColors.ink,
      appBar: AppBar(
        backgroundColor: HerdColors.ink,
        foregroundColor: HerdColors.paper,
        title: const Text('Scan a herd QR'),
      ),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  error.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Camera permission is needed to scan. You can still type the herd code.'
                      : 'The camera could not start. You can still type the herd code.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(color: HerdColors.grass, width: 5),
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 56,
            child: Text(
              _wrong
                  ? "That isn't a Herd Instinct code"
                  : 'Point at a herd member\'s QR code',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _wrong ? HerdColors.thistle : Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
