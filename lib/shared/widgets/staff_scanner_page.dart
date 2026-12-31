import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/constants/app_colors.dart';
import 'staff_layout.dart';
import 'status_panel.dart';

class StaffScannerPage extends StatefulWidget {
  final String title;
  final String eventName;
  final String guidance;
  final String? backLabel;
  final VoidCallback? onBack;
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
    this.onBack,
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
                style: const TextStyle(color: Color(0xFFD5DCDC)),
              ),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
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
                        if (widget.error == null)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: ColoredBox(
                              color: const Color(0xD91F2F2F),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  10,
                                  16,
                                  10,
                                ),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: Text(
                                    widget.guidance,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Color(0xFFD5DCDC),
                                      height: 1.4,
                                    ),
                                  ),
                                ),
                              ),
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
                  errorBuilder: (context, error) => Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 380),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(12),
                        child: StaffSection(
                          children: [
                            StatusPanel(
                              title: 'Camera chưa sẵn sàng',
                              message:
                                  error.errorCode ==
                                      MobileScannerErrorCode.permissionDenied
                                  ? 'Mở cài đặt ứng dụng để cấp quyền camera.'
                                  : 'Không mở được camera. Vui lòng thử lại.',
                              color: AppColors.error,
                              icon: Icons.no_photography_outlined,
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () => setState(() => _attempt++),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Thử lại camera'),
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
                borderRadius: BorderRadius.circular(12),
                child: StatusPanel(
                  message: error,
                  icon: Icons.error_outline,
                  color: AppColors.error,
                ),
              ),
            if (widget.backLabel case final label?)
              OutlinedButton(
                onPressed: widget.onBack ?? () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(240, 48),
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white),
                ),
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
      Paint()..color = const Color(0x661F2F2F),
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
