import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../../check_in/domain/check_in_models.dart';
import '../../../check_in/presentation/controller/check_in_controller.dart';
import '../../domain/staff_assignment_schedule.dart';

class StaffEventSelectionScreen extends StatelessWidget {
  final CheckInController controller;

  const StaffEventSelectionScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => StaffEventSelection(
    assignments: controller.assignments,
    busy: controller.busy,
    offline: controller.offline,
    error: controller.error,
    selectionNotice: controller.selectionNotice,
    subtitle: 'Chọn giải để bắt đầu check-in runner.',
    emptyMessage:
        'Chưa có phân công Staff. Liên hệ ban tổ chức để được phân công check-in.',
    buttonLabel: 'Vào check-in',
    buttonIcon: Icons.how_to_reg_outlined,
    onRefresh: controller.refresh,
    onSelect: controller.select,
  );
}

class StaffEventSelection extends StatelessWidget {
  final List<StaffAssignment> assignments;
  final bool busy;
  final bool offline;
  final String? error;
  final String? selectionNotice;
  final String subtitle;
  final String emptyMessage;
  final String buttonLabel;
  final IconData buttonIcon;
  final Future<void> Function() onRefresh;
  final VoidCallback? onRetry;
  final ValueChanged<StaffAssignment> onSelect;

  const StaffEventSelection({
    super.key,
    required this.assignments,
    required this.busy,
    required this.error,
    required this.selectionNotice,
    required this.subtitle,
    required this.emptyMessage,
    required this.buttonLabel,
    required this.buttonIcon,
    required this.onRefresh,
    required this.onSelect,
    this.offline = false,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    child: StaffContent(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        StaffHeader(
          icon: Icons.event_outlined,
          title: 'Giải được phân công',
          subtitle: subtitle,
        ),
        const SizedBox(height: 16),
        if (busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        if (error case final error?) ...[
          StatusPanel(
            message: error,
            color: AppColors.error,
            icon: Icons.error_outline,
            action: onRetry == null
                ? null
                : TextButton(onPressed: onRetry, child: const Text('Thử lại')),
          ),
          const SizedBox(height: 12),
        ],
        if (offline) ...[
          const StatusPanel(
            message:
                'Mất kết nối. Đang hiển thị các phân công đã lưu trên máy.',
            icon: Icons.wifi_off,
            color: AppColors.warning,
          ),
          const SizedBox(height: 12),
        ],
        if (selectionNotice case final notice?) ...[
          StatusPanel(message: notice, icon: Icons.event_busy_outlined, color: AppColors.warning),
          const SizedBox(height: 12),
        ],
        if (!busy && error == null && assignments.isEmpty)
          StatusPanel(
            message: emptyMessage,
            icon: Icons.assignment_ind_outlined,
          ),
        for (final phase in staffPhaseLabels.entries) ...[
          if (assignments.any((a) => staffAssignmentPhase(a) == phase.key))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                phase.value,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          for (final assignment in assignments.where(
            (a) => staffAssignmentPhase(a) == phase.key,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StaffSection(
                title: assignment.eventName,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      StaffTag(
                        assignment.roleLabel,
                        color: AppColors.textSecondary,
                      ),
                    ],
                  ),
                  for (final detail in [
                    (
                      Icons.calendar_today_outlined,
                      staffAssignmentSchedule(assignment),
                    ),
                    if (assignment.stationLabel case final station?)
                      (Icons.location_on_outlined, station),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(detail.$1, size: 18, color: AppColors.textMuted),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              detail.$2,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: busy || error != null
                        ? null
                        : () => onSelect(assignment),
                    icon: Icon(buttonIcon),
                    label: Text(buttonLabel),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
