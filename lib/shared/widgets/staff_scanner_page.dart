import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/app_colors.dart';
import 'status_panel.dart';

class StaffScannerPage extends StatefulWidget {
  final String title;
  final String eventName;
  final String guidance;
  final String? backLabel;
  final bool busy;
  final String? error;
  final ValueChanged<BarcodeCapture> onDetect;

  const StaffScannerPage({
    super.key,
    required this.title,
    required this.eventName,
    required this.guidance,
    required this.onDetect,
    this.backLabel,
    this.busy = false,
    this.error,
  });

  @override
  State<StaffScannerPage> createState() => _StaffScannerPageState();
}

class _StaffScannerPageState extends State<StaffScannerPage> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.textPrimary,
    appBar: AppBar(
      backgroundColor: AppColors.textPrimary,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      titleTextStyle: const TextStyle(
        color: Colors.white,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
      title: Text(widget.title),
    ),
    body: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                widget.eventName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFCBD5E1)),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: MobileScanner(
                  key: ValueKey(_attempt),
                  onDetect: widget.onDetect,
                  overlayBuilder: (context, constraints) => IgnorePointer(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CustomPaint(
                          painter: _ScanFrame(
                            widget.error == null
                                ? const Color(0xFFFFAB85)
                                : Colors.redAccent,
                          ),
                        ),
                        if (widget.busy)
                          const Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ),
                  errorBuilder: (context, error) => ColoredBox(
                    color: const Color(0xFF1E293B),
                    child: Center(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.no_photography_outlined,
                              color: Colors.white,
                              size: 32,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              error.errorCode ==
                                      MobileScannerErrorCode.permissionDenied
                                  ? 'Chưa được cấp quyền camera. Mở cài đặt ứng dụng để cấp quyền.'
                                  : 'Không mở được camera. Vui lòng thử lại.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => setState(() => _attempt++),
                              child: const Text('Thử lại camera'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (widget.error case final error?)
              Material(
                color: AppColors.errorBg,
                borderRadius: BorderRadius.circular(16),
                child: StatusPanel(
                  message: error,
                  icon: Icons.error_outline,
                  color: AppColors.error,
                ),
              )
            else
              Text(
                widget.guidance,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFCBD5E1), height: 1.4),
              ),
            if (widget.backLabel case final label?)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: Text(label),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ScanFrame extends CustomPainter {
  final Color color;
  const _ScanFrame(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final side = math.min(size.shortestSide * .72, 260.0);
    if (side <= 0) return;
    final frame = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    final opening = RRect.fromRectAndRadius(frame, const Radius.circular(16));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(opening),
      Paint()..color = const Color(0x660F172A),
    );
    canvas.drawRRect(
      opening,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(covariant _ScanFrame oldDelegate) =>
      color != oldDelegate.color;
}
