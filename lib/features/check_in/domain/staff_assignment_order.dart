import 'check_in_models.dart';

/// Giai đoạn của giải so với hôm nay (giờ Việt Nam), giống `phase` của API /staff/me.
enum StaffAssignmentPhase {
  ongoing('Đang diễn ra'),
  upcoming('Sắp tới'),
  past('Đã qua');

  final String label;
  const StaffAssignmentPhase(this.label);
}

/// Ngày hôm nay theo giờ Việt Nam (UTC+7), không phụ thuộc múi giờ của máy.
DateTime vietnamToday([DateTime? nowUtc]) {
  final vn = (nowUtc ?? DateTime.now()).toUtc().add(const Duration(hours: 7));
  return DateTime.utc(vn.year, vn.month, vn.day);
}

DateTime? _day(String? value) {
  final parsed = DateTime.tryParse(value ?? '');
  return parsed == null
      ? null
      : DateTime.utc(parsed.year, parsed.month, parsed.day);
}

/// Ngày cuối của giải: EndDate nếu có, không thì EventDate.
DateTime? assignmentLastDay(StaffAssignment a) =>
    _day(a.endDate) ?? _day(a.eventDate);

/// Server báo `past` (đã kết thúc hoặc bị huỷ) thì giữ nguyên; còn lại tính lại theo ngày
/// để danh sách đọc từ cache offline của hôm trước vẫn đúng.
StaffAssignmentPhase assignmentPhase(StaffAssignment a, [DateTime? today]) {
  if (a.phase == 'past') return StaffAssignmentPhase.past;
  final start = _day(a.eventDate);
  if (start == null) {
    return a.phase == 'ongoing'
        ? StaffAssignmentPhase.ongoing
        : StaffAssignmentPhase.upcoming;
  }
  final day = today ?? vietnamToday();
  final last = assignmentLastDay(a) ?? start;
  if (last.isBefore(day)) return StaffAssignmentPhase.past;
  if (!start.isAfter(day)) return StaffAssignmentPhase.ongoing;
  return StaffAssignmentPhase.upcoming;
}

/// Đang diễn ra → sắp tới (gần nhất trước) → đã qua (mới nhất trước).
List<StaffAssignment> sortStaffAssignments(
  Iterable<StaffAssignment> items, [
  DateTime? today,
]) {
  final day = today ?? vietnamToday();
  final far = DateTime.utc(9999);
  final list = items.toList();
  int compare(StaffAssignment a, StaffAssignment b) {
    final pa = assignmentPhase(a, day);
    final pb = assignmentPhase(b, day);
    if (pa != pb) return pa.index.compareTo(pb.index);
    final byDate = pa == StaffAssignmentPhase.past
        ? (assignmentLastDay(b) ?? far).compareTo(assignmentLastDay(a) ?? far)
        : (_day(a.eventDate) ?? far).compareTo(_day(b.eventDate) ?? far);
    return byDate != 0 ? byDate : a.eventName.compareTo(b.eventName);
  }

  list.sort(compare);
  return list;
}

/// Nhãn ngày giải dạng dd/MM/yyyy hoặc dd/MM/yyyy – dd/MM/yyyy.
String staffEventDateLabel(StaffAssignment a) {
  final start = _day(a.eventDate);
  if (start == null) return '';
  String fmt(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  final last = assignmentLastDay(a) ?? start;
  return last == start ? fmt(start) : '${fmt(start)} – ${fmt(last)}';
}
