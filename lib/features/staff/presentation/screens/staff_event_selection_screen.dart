import 'package:flutter/material.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../shared/widgets/staff_layout.dart';
import '../../../../shared/widgets/status_panel.dart';
import '../../../check_in/presentation/controller/check_in_controller.dart';
import '../../domain/staff_assignment_schedule.dart';

class StaffEventSelectionScreen extends StatelessWidget {
  final CheckInController controller;

  const StaffEventSelectionScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: controller.refresh,
    child: StaffContent(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const StaffHeader(
          icon: Icons.event_outlined,
          title: 'Giải được phân công',
          subtitle: 'Chọn giải để bắt đầu check-in runner.',
        ),
        const SizedBox(height: 16),
        if (controller.busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        if (controller.error case final error?) ...[
          StatusPanel(
            message: error,
            color: AppColors.error,
            icon: Icons.error_outline,
          ),
          const SizedBox(height: 12),
        ],
        if (controller.offline) ...[
          const StatusPanel(
            message:
                'Mất kết nối. Đang hiển thị các phân công đã lưu trên máy.',
            icon: Icons.wifi_off,
          ),
          const SizedBox(height: 12),
        ],
        if (controller.selectionNotice case final notice?) ...[
          StatusPanel(message: notice, icon: Icons.event_busy_outlined),
          const SizedBox(height: 12),
        ],
        if (!controller.busy &&
            controller.error == null &&
            controller.assignments.isEmpty)
          const StatusPanel(
            message:
                'Chưa có phân công Staff. Liên hệ ban tổ chức để được phân công check-in.',
            icon: Icons.assignment_ind_outlined,
          ),
        for (final phase in staffPhaseLabels.entries) ...[
          if (controller.assignments.any(
            (a) => staffAssignmentPhase(a) == phase.key,
          ))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                phase.value,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          for (final assignment in controller.assignments.where(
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
                        color: AppColors.primaryDark,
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
                    onPressed: controller.busy || controller.error != null
                        ? null
                        : () => controller.select(assignment),
                    icon: const Icon(Icons.how_to_reg_outlined),
                    label: const Text('Vào check-in'),
                  ),
                ],
              ),
            ),
        ],
      ],
    ),
  );
}
