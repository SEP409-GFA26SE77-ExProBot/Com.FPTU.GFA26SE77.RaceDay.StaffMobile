import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../shared/widgets/staff_scanner_page.dart';

class QrScannerScreen extends StatefulWidget {
  final String eventName;
  final VoidCallback onManualLookup;
  const QrScannerScreen({
    super.key,
    required this.eventName,
    required this.onManualLookup,
  });
  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  bool _returned = false;
  @override
  Widget build(BuildContext context) => StaffScannerPage(
    title: 'Quét QR vé runner',
    eventName: widget.eventName,
    guidance: 'Đưa mã QR trên vé RunnerMobile vào khung.',
    backLabel: 'Nhập BIB / CCCD',
    onBack: () {
      if (_returned) return;
      _returned = true;
      widget.onManualLookup();
      Navigator.of(context).pop();
    },
    onDetect: (capture) {
      if (_returned || !mounted) return;
      for (final barcode in capture.barcodes) {
        final raw = barcode.rawValue?.trim();
        if (barcode.format == BarcodeFormat.qrCode &&
            raw != null &&
            raw.isNotEmpty) {
          _returned = true;
          Navigator.of(context).pop(raw);
          break;
        }
      }
    },
  );
}
