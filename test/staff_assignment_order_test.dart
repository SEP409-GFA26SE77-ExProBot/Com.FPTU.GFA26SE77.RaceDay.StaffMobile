import 'package:flutter_test/flutter_test.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/domain/staff_assignment_order.dart';

StaffAssignment event(
  String name,
  String? date, {
  String? endDate,
  String? phase,
}) => StaffAssignment({
  'eventId': name,
  'eventName': name,
  'role': 'race-staff',
  'status': 'active',
  'eventDate': date,
  'endDate': endDate,
  'phase': phase,
});

void main() {
  final today = DateTime.utc(2026, 12, 15);

  test('Vietnam today rolls over at 17:00 UTC', () {
    expect(
      vietnamToday(DateTime.utc(2026, 12, 14, 16, 59)),
      DateTime.utc(2026, 12, 14),
    );
    expect(
      vietnamToday(DateTime.utc(2026, 12, 14, 17)),
      DateTime.utc(2026, 12, 15),
    );
  });

  test('Phase follows event dates; server past (cancelled) wins', () {
    expect(
      assignmentPhase(event('a', '2026-12-15'), today),
      StaffAssignmentPhase.ongoing,
    );
    expect(
      assignmentPhase(event('b', '2026-12-14', endDate: '2026-12-15'), today),
      StaffAssignmentPhase.ongoing,
    );
    expect(
      assignmentPhase(event('c', '2026-12-20'), today),
      StaffAssignmentPhase.upcoming,
    );
    expect(
      assignmentPhase(event('d', '2026-12-14'), today),
      StaffAssignmentPhase.past,
    );
    expect(
      assignmentPhase(event('e', '2026-12-20', phase: 'past'), today),
      StaffAssignmentPhase.past,
    );
    // Cache offline của hôm trước: server từng báo upcoming nhưng hôm nay đã là ngày giải.
    expect(
      assignmentPhase(event('f', '2026-12-15', phase: 'upcoming'), today),
      StaffAssignmentPhase.ongoing,
    );
  });

  test('Sort: ongoing, then nearest upcoming, then most recent past', () {
    final sorted = sortStaffAssignments([
      event('past-old', '2026-10-01'),
      event('upcoming-far', '2027-01-10'),
      event('past-recent', '2026-12-01'),
      event('upcoming-near', '2026-12-20'),
      event('today', '2026-12-15'),
    ], today);
    expect(sorted.map((a) => a.eventName), [
      'today',
      'upcoming-near',
      'upcoming-far',
      'past-recent',
      'past-old',
    ]);
  });

  test('Date label shows a range for multi-day events', () {
    expect(staffEventDateLabel(event('a', '2026-12-15')), '15/12/2026');
    expect(
      staffEventDateLabel(event('b', '2026-12-14', endDate: '2026-12-15')),
      '14/12/2026 – 15/12/2026',
    );
  });
}
