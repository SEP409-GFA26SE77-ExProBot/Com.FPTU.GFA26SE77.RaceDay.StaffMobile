import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/errors/app_exceptions.dart';
import '../../../shared/widgets/staff_scanner_page.dart';

/// Scans the organizer's rotating check-in QR. Pops `true` once the server
/// accepts the code; a wrong code shows an error and scanning continues.
class StaffCheckInScanScreen extends StatefulWidget {
  final String eventName;
  final Future<void> Function(String code) onCode;

  const StaffCheckInScanScreen({
    super.key,
    required this.eventName,
    required this.onCode,
  });

  @override
  State<StaffCheckInScanScreen> createState() => _StaffCheckInScanScreenState();
}

class _StaffCheckInScanScreenState extends State<StaffCheckInScanScreen> {
  static const _retryDelay = Duration(seconds: 2);
  bool _verifying = false;
  bool _done = false;
  String? _error;
  String? _lastRejected;
  DateTime? _lastRejectedAt;

  Future<void> _onDetect(BarcodeCapture capture) async {
    if (_verifying || _done || !mounted) return;
    String? raw;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue?.trim();
      if (barcode.format == BarcodeFormat.qrCode &&
          value != null &&
          value.isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) return;
    // The camera keeps reporting the same code; don't resend a rejected one at once.
    final rejectedAt = _lastRejectedAt;
    if (raw == _lastRejected &&
        rejectedAt != null &&
        DateTime.now().difference(rejectedAt) < _retryDelay) {
      return;
    }

    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await widget.onCode(raw);
      if (!mounted) return;
      _done = true;
      Navigator.of(context).pop(true);
    } on AppException catch (error) {
      _reject(raw, error.message);
    } catch (_) {
      _reject(raw, 'Không check-in được. Vui lòng thử lại.');
    }
  }

  void _reject(String raw, String message) {
    if (!mounted) return;
    _lastRejected = raw;
    _lastRejectedAt = DateTime.now();
    setState(() {
      _verifying = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) => StaffScannerPage(
    title: 'Quét QR check-in',
    eventName: widget.eventName,
    guidance: _verifying
        ? 'Đang kiểm tra mã…'
        : 'Quét mã check-in của BTC. Mã đổi mỗi 60 giây.',
    busy: _verifying,
    error: _error,
    onDetect: (capture) => unawaited(_onDetect(capture)),
  );
}
