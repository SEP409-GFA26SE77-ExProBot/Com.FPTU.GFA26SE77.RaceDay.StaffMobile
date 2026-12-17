import 'package:intl/intl.dart';
import '../../check_in/domain/check_in_models.dart';
import '../../check_in/domain/staff_assignment_order.dart';

export '../../check_in/domain/staff_assignment_order.dart'
    show sortStaffAssignments;

const staffPhaseLabels = {
  'ongoing': 'Đang diễn ra',
  'upcoming': 'Sắp tới',
  'past': 'Đã qua',
};

String staffAssignmentPhase(StaffAssignment assignment, {DateTime? now}) =>
    assignmentPhase(assignment, vietnamToday(now)).name;

String staffAssignmentSchedule(StaffAssignment a) {
  final start = DateTime.tryParse(a.eventDate ?? '');
  final end = DateTime.tryParse(a.endDate ?? '');
  final format = DateFormat('dd/MM/yyyy');
  final dates = start == null
      ? 'Chưa cập nhật lịch'
      : end != null && end.isAfter(start)
      ? '${format.format(start)} – ${format.format(end)}'
      : format.format(start);
  final time = a.startTime;
  return time != null && time.length >= 5
      ? '$dates · Xuất phát ${time.substring(0, 5)}'
      : dates;
}
