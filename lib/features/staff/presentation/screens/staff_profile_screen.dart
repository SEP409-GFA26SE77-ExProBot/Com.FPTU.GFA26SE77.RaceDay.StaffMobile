import 'package:flutter/material.dart';

import '../../../../shared/widgets/staff_layout.dart';
import '../../../authentication/domain/entities/user_entity.dart';
import '../../../check_in/domain/check_in_models.dart';
import '../../domain/staff_assignment_schedule.dart';

class StaffProfileScreen extends StatelessWidget {
  final UserEntity user;
  final StaffAssignment? assignment;

  const StaffProfileScreen({super.key, required this.user, this.assignment});

  @override
  Widget build(BuildContext context) {
    final name = user.fullName?.trim() ?? '';
    final email = user.email?.trim() ?? '';
    final role = switch (user.role.trim().toLowerCase()) {
      'race-staff' ||
      'racestaff' ||
      'race_staff' ||
      'volunteer' ||
      'coordinator' => 'Nhân sự giải chạy',
      'photographer' => 'Nhiếp ảnh gia',
      '' || 'unknown' => 'Chưa xác định vai trò',
      _ => user.role.trim(),
    };
    final selected = assignment;
    final station = selected?.stationLabel?.trim() ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Thông tin nhân sự')),
      body: SafeArea(
        top: false,
        child: StaffContent(
          children: [
            StaffHeader(
              icon: Icons.badge_outlined,
              title: name.isEmpty ? user.username : name,
              subtitle: role,
            ),
            const SizedBox(height: 12),
            StaffSection(
              title: 'Tài khoản',
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person_outline),
                  title: const Text('Tên đăng nhập'),
                  subtitle: Text(user.username),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email'),
                  subtitle: Text(email.isEmpty ? 'Chưa có email' : email),
                ),
              ],
            ),
            const SizedBox(height: 12),
            StaffSection(
              title: 'Phân công hiện tại',
              children: [
                if (selected == null)
                  const Text('Chưa chọn giải')
                else ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(selected.eventName),
                    subtitle: Text(staffAssignmentSchedule(selected)),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.place_outlined),
                    title: Text(
                      station.isEmpty ? 'Chưa gán quầy / trạm' : station,
                    ),
                    subtitle: Text(selected.roleLabel),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
