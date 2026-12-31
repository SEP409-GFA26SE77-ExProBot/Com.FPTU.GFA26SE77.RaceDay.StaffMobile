import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

class StatusPanel extends StatelessWidget {
  final String message;
  final String? title;
  final IconData icon;
  final Color color;
  final Widget? action;
  const StatusPanel({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.info_outline,
    this.color = AppColors.textSecondary,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    // Trình đọc màn hình đọc ngay khi thông báo xuất hiện.
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.tint(color),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title case final heading?) ...[
                      Text(
                        heading,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(message, style: const TextStyle(height: 1.5)),
                  ],
                ),
              ),
            ],
          ),
          if (action != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: action),
        ],
      ),
    ),
  );
}
