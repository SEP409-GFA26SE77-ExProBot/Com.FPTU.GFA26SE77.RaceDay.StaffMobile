import 'package:intl/intl.dart';
import '../../check_in/domain/check_in_models.dart';

const staffPhaseLabels = {
  'ongoing': 'Đang diễn ra',
  'upcoming': 'Sắp tới',
  'past': 'Đã qua',
};

String staffAssignmentPhase(StaffAssignment assignment, {DateTime? now}) {
  final phase = assignment.data['phase'];
  if (staffPhaseLabels.containsKey(phase)) return phase as String;
  final start = DateTime.tryParse(assignment.eventDate ?? '');
  if (start == null) return 'upcoming';
  final end = DateTime.tryParse(assignment.endDate ?? '');
  final last = end != null && end.isAfter(start) ? end : start;
  final vietnam = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
  final today = DateTime.utc(vietnam.year, vietnam.month, vietnam.day);
  DateTime day(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);
  if (day(last).isBefore(today)) return 'past';
  return day(start).isAfter(today) ? 'upcoming' : 'ongoing';
}

List<StaffAssignment> sortStaffAssignments(
  Iterable<StaffAssignment> assignments, {
  DateTime? now,
}) {
  final instant = now ?? DateTime.now();
  final phases = staffPhaseLabels.keys.toList();
  String lastDay(StaffAssignment a) =>
      a.endDate != null && a.endDate!.compareTo(a.eventDate ?? '') > 0
      ? a.endDate!
      : a.eventDate ?? '';
  return assignments.toList()..sort((a, b) {
    final phase = staffAssignmentPhase(a, now: instant);
    final rank = phases
        .indexOf(phase)
        .compareTo(phases.indexOf(staffAssignmentPhase(b, now: instant)));
    if (rank != 0) return rank;
    final date = phase == 'past'
        ? lastDay(b).compareTo(lastDay(a))
        : (a.eventDate ?? '9999').compareTo(b.eventDate ?? '9999');
    return date != 0 ? date : a.eventName.compareTo(b.eventName);
  });
}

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
