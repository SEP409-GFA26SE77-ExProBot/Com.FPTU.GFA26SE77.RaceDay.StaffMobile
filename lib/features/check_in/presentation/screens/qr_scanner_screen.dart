import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../../shared/widgets/staff_scanner_page.dart';

class QrScannerScreen extends StatefulWidget {
  final String eventName;
  const QrScannerScreen({super.key, required this.eventName});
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
    backLabel: 'Quay về nhập BIB',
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
