import 'duty_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/errors/app_exceptions.dart';
import 'package:staff_mobile/core/network/api_client.dart';
import 'package:staff_mobile/features/authentication/domain/entities/user_entity.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_input.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_repository.dart';
import 'package:staff_mobile/features/check_in/domain/staff_assignment_order.dart'
    show vietnamToday;
import 'package:staff_mobile/features/check_in/presentation/controller/check_in_controller.dart';
import 'package:staff_mobile/features/photographer/data/datasources/photo_analytics_remote_data_source.dart';
import 'package:staff_mobile/features/photographer/presentation/screens/photo_analytics_screen.dart';
import 'package:staff_mobile/features/positioning/presentation/position_tracking.dart';
import 'package:staff_mobile/features/staff/data/staff_event_selection_store.dart';
import 'package:staff_mobile/features/staff/domain/staff_assignment_schedule.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_event_selection_screen.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_screen.dart';
import 'package:staff_mobile/shared/widgets/workspace_scaffold.dart';

StaffAssignment assignment(
  String id, {
  String phase = 'upcoming',
  String role = 'race-staff',
  String status = 'active',
}) => StaffAssignment({
  'eventId': id,
  'eventName': 'Giải $id',
  'role': role,
  'status': status,
  'phase': phase,
  'eventDate': phase == 'ongoing'
      ? vietnamToday().toIso8601String().split('T').first
      : '2027-01-01',
  'endDate': phase == 'ongoing' ? null : '2027-01-03',
  'startTime': '06:30:00',
});

class _Repository implements CheckInRepository {
  @override
  Future<Uint8List> kitPhotoBytes(String registrationId) =>
      throw UnimplementedError();
  @override
  Future<Uint8List> identityPhotoBytes(String registrationId) =>
      throw UnimplementedError();

  List<StaffAssignment> rows = [
    assignment('A', phase: 'ongoing'),
    assignment('B'),
  ];
  final entryRequests = <String>[];
  bool offline = false, fail = false;
  Completer<DateTime>? kitGate;
  @override
  Future<Loaded<List<StaffAssignment>>> assignments() async {
    if (fail) throw NetworkException('Mất kết nối');
    return Loaded(rows, offline: offline);
  }

  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async {
    entryRequests.add(eventId);
    return Loaded([
      CheckInEntry({
        'registrationId': 'r-$eventId',
        'fullName': 'Runner $eventId',
        'bibNumber': '0001',
        'status': 'confirmed',
        'checkedIn': false,
      }),
    ], offline: offline);
  }

  @override
  Future<List<PendingCheckIn>> pending() async => [
    PendingCheckIn({
      'registrationId': 'old',
      'eventId': 'A',
      'bib': '0009',
      'fullName': 'Old runner',
    }),
  ];
  @override
  Future<bool> synchronize(Set<String> activeEventIds) async => !offline;
  @override
  Future<Loaded<List<CheckInEntry>>> groupMembers(
    String eventId,
    String groupId,
  ) async => const Loaded([]);
  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    'registrationId': 'r-${input.eventId}',
    'eventId': input.eventId,
    'groupId': 'g1',
    'fullName': 'Preview',
    'status': 'confirmed',
    'checkedIn': false,
  });
  @override
  Future<CheckInResult> checkIn(CheckInInput input) async =>
      throw UnimplementedError();
  @override
  Future<DateTime> confirmKit(
    String eventId,
    String registrationId, {
    Json? handover,
  }) async => kitGate == null ? DateTime.utc(2026) : kitGate!.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'server past phase is authoritative and dates use Vietnam day boundaries and multi-day events',
    () {
      final now = DateTime.parse('2026-12-14T18:00:00Z'); // 15/12 in Vietnam.
      StaffAssignment dated(String start, String end) =>
          StaffAssignment({'eventId': 'x', 'eventDate': start, 'endDate': end});
      expect(
        staffAssignmentPhase(assignment('cancelled', phase: 'past'), now: now),
        'past',
      );
      expect(
        staffAssignmentPhase(dated('2026-12-15', '2026-12-16'), now: now),
        'ongoing',
      );
      expect(
        staffAssignmentPhase(dated('2026-12-13', '2026-12-15'), now: now),
        'ongoing',
      );
      expect(
        staffAssignmentPhase(dated('2026-12-14', '2026-12-14'), now: now),
        'past',
      );
      expect(
        staffAssignmentPhase(dated('2026-12-16', '2026-12-16'), now: now),
        'upcoming',
      );
      expect(
        staffAssignmentPhase(
          StaffAssignment({
            ...dated('2026-12-15', '2026-12-16').data,
            'phase': 'upcoming',
          }),
          now: now,
        ),
        'ongoing',
      );
      expect(
        staffAssignmentPhase(
          StaffAssignment({
            ...dated('2026-12-14', '2026-12-14').data,
            'phase': 'ongoing',
          }),
          now: now,
        ),
        'past',
      );
      expect(
        staffAssignmentSchedule(assignment('A')),
        '01/01/2027 – 03/01/2027 · Xuất phát 06:30',
      );
      final rows = [
        assignment('past-old', phase: 'past'),
        assignment('future'),
        assignment('current', phase: 'ongoing'),
      ];
      expect(sortStaffAssignments(rows).map((a) => a.eventId), [
        'current',
        'future',
        'past-old',
      ]);
    },
  );

  test(
    'saved event is isolated by account and restored only from current active staff assignments',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final store = StaffEventSelectionStore(prefs, 'staff-1');
      final other = StaffEventSelectionStore(prefs, 'staff-2');
      final repo = _Repository();
      final c = CheckInController(repo, selectionStore: store);
      await c.refresh();
      expect(c.selected, isNull);
      await c.select(c.assignments.last);
      expect(store.eventId, 'B');
      expect(other.eventId, isNull);
      c.dispose();
      final reopened = CheckInController(repo, selectionStore: store);
      await reopened.refresh();
      expect(reopened.selected!.eventId, 'B');
      expect(repo.entryRequests.last, 'B');
      reopened.dispose();
      final secondUser = CheckInController(repo, selectionStore: other);
      await secondUser.refresh();
      expect(secondUser.selected, isNull);
      secondUser.dispose();
    },
  );

  test(
    'removed or wrong-role assignments clear the saved event and allow choosing another valid event',
    () async {
      final store = StaffEventSelectionStore(
        await SharedPreferences.getInstance(),
        's',
      );
      await store.save('B');
      final repo = _Repository()
        ..rows = [
          assignment('A'),
          assignment('B', role: 'photographer'),
          assignment('C', status: 'inactive'),
        ];
      final c = CheckInController(repo, selectionStore: store);
      await c.refresh();
      expect(c.selected, isNull);
      expect(store.eventId, isNull);
      expect(repo.entryRequests, isEmpty);
      expect(c.selectionNotice, contains('không còn được phân công'));
      expect(c.error, isNull);
      await c.select(c.assignments.single);
      expect(c.selected!.eventId, 'A');
      expect(store.eventId, 'A');
      repo.rows = [];
      await c.refresh();
      expect(c.selected, isNull);
      expect(c.entries, isEmpty);
      expect(store.eventId, isNull);
      c.dispose();
    },
  );

  test(
    'network failure preserves saved choice, while cached offline context is marked offline and revalidated later',
    () async {
      final store = StaffEventSelectionStore(
        await SharedPreferences.getInstance(),
        's',
      );
      await store.save('B');
      final repo = _Repository()..fail = true;
      final c = CheckInController(repo, selectionStore: store);
      await c.refresh();
      expect(c.selected, isNull);
      expect(store.eventId, 'B');
      repo.fail = false;
      repo.offline = true;
      await c.refresh();
      expect(c.selected!.eventId, 'B');
      expect(c.offline, isTrue);
      repo.offline = false;
      repo.rows.removeWhere((a) => a.eventId == 'B');
      await c.refresh();
      expect(c.selected, isNull);
      expect(store.eventId, isNull);
      c.dispose();
    },
  );

  test(
    'switching events clears preview and group context without moving queued check-ins',
    () async {
      final repo = _Repository();
      final c = CheckInController(repo);
      await c.refresh();
      await c.select(c.assignments.first);
      await c.submit('0001', fromQr: false);
      expect(c.preview!.eventId, 'A');
      expect(c.groupId, 'g1');
      await c.select(c.assignments.last);
      expect(c.preview, isNull);
      expect(c.groupId, isNull);
      expect(c.lastResult, isNull);
      expect(c.entries.single.fullName, 'Runner B');
      expect(c.pending.single.eventId, 'A');
      expect(await c.verify(), isNull);
      c.dispose();
    },
  );

  test('event switching waits until kit confirmation completes', () async {
    final repo = _Repository()..kitGate = Completer<DateTime>();
    final c = CheckInController(repo);
    await c.refresh();
    await c.select(c.assignments.first);
    c.entries = [CheckInEntry({...c.entries.single.data, 'checkedIn': true})];
    final sending = c.confirmKit('r-A');
    expect(c.kitBusy, 'r-A');
    await c.select(c.assignments.last);
    expect(c.selected!.eventId, 'A');
    repo.kitGate!.complete(DateTime.utc(2026));
    await sending;
    await c.select(c.assignments.last);
    expect(c.selected!.eventId, 'B');
    c.dispose();
  });

  test(
    'switching tracking context stops GPS and clears alerts without checking in automatically',
    () {
      final tracking = PositionTracking('test')
        ..lifecycle(AppLifecycleState.paused);
      tracking.selectEvent('A');
      tracking.enabled = true;
      tracking.broomArrival = 'Old checkpoint';
      tracking.selectEvent('B');
      expect(tracking.eventId, 'B');
      expect(tracking.enabled, isFalse);
      expect(tracking.broomArrival, isNull);
      tracking.dispose();
    },
  );

  testWidgets(
    'staff event selection shows ongoing and upcoming events but hides past events',
    (tester) async {
      final repo = _Repository()
        ..rows = [
          assignment('Past', phase: 'past'),
          StaffAssignment({
            ...assignment('Expired').data,
            'eventDate': '2020-01-01',
            'endDate': '2020-01-03',
          }),
          assignment('Soon'),
          assignment('Now', phase: 'ongoing'),
        ];
      final c = CheckInController(repo);
      await c.refresh();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: StaffEventSelectionScreen(controller: c)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đang diễn ra'), findsOneWidget);
      expect(find.text('Sắp tới'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Đang diễn ra')).dy,
        lessThan(tester.getTopLeft(find.text('Sắp tới')).dy),
      );
      expect(
        find.text('01/01/2027 – 03/01/2027 · Xuất phát 06:30'),
        findsWidgets,
      );
      expect(find.text('Giải Now'), findsOneWidget);
      expect(find.text('Giải Soon'), findsOneWidget);
      expect(find.text('Giải Past'), findsNothing);
      expect(find.text('Giải Expired'), findsNothing);
      expect(find.text('Đã qua'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets('staff event selection is empty when all events are past', (
    tester,
  ) async {
    final store = StaffEventSelectionStore(
      await SharedPreferences.getInstance(),
      's',
    );
    await store.save('Past');
    final repo = _Repository()..rows = [assignment('Past', phase: 'past')];
    final c = CheckInController(repo, selectionStore: store);
    await c.refresh();
    expect(c.assignments, isEmpty);
    expect(c.selected, isNull);
    expect(store.eventId, isNull);
    expect(repo.entryRequests, isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: StaffEventSelectionScreen(controller: c)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giải Past'), findsNothing);
    expect(find.text('Đã qua'), findsNothing);
    expect(find.textContaining('Chưa có phân công Staff'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });

  testWidgets(
    'StaffScreen restores its saved event on reopen without enabling GPS',
    (tester) async {
      const user = UserEntity(
        id: 'staff-1',
        username: 's',
        role: 'Race-staff',
        token: 'test',
      );
      final store = StaffEventSelectionStore(
        await SharedPreferences.getInstance(),
        user.id!,
      );
      await store.save('B');
      final repo = _Repository();
      Future<void> show() async {
        await tester.pumpWidget(
          MaterialApp(
            home: StaffScreen(
              tracking: dutyTrackingFixture(),
              user: user,
              repository: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        'B',
      );
      await tester.pumpWidget(const SizedBox());
      await show();
      expect(repo.entryRequests.last, 'B');
      await tester.tap(find.byTooltip('Mở menu RaceDay'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(SwitchListTile),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'photographer chooses the only assignment after retry even with a saved choice',
    (tester) async {
      const user = UserEntity(
        id: 'photo',
        username: 'photo',
        role: 'Photographer',
        token: 'test',
      );
      final store = StaffEventSelectionStore(
        await SharedPreferences.getInstance(),
        user.id!,
      );
      await store.save('B');
      var fail = true;
      final paths = <String>[];
      final remote = PhotoAnalyticsRemoteDataSource(
        token: 'test',
        client: ApiClient(
          client: MockClient((r) async {
            paths.add(r.url.path);
            return http.Response(
              jsonEncode(
                r.url.path.endsWith('/staff/me')
                    ? [assignment('B', role: 'photographer').data]
                    : {'total': 1},
              ),
              fail ? 503 : 200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoAnalyticsScreen(user: user, remote: remote),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        isNull,
      );
      fail = false;
      paths.clear();
      await tester.tap(find.text('Thử lại'));
      await tester.pumpAndSettle();
      expect(paths, ['/api/v1/event/staff/me']);
      expect(find.text('Giải B'), findsOneWidget);
      expect(find.text('Thống kê ảnh'), findsNothing);
      await tester.tap(find.text('Xem thống kê'));
      await tester.pumpAndSettle();
      expect(paths, hasLength(8));
      expect(paths.skip(1).every((p) => p.contains('/B/')), isTrue);
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        'B',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final endedByDate in [false, true]) {
    testWidgets('photographer leaves an ended event (date: $endedByDate)', (
      tester,
    ) async {
      var ended = false;
      final paths = <String>[];
      final remote = PhotoAnalyticsRemoteDataSource(
        token: 'test',
        client: ApiClient(
          client: MockClient((request) async {
            paths.add(request.url.path);
            return http.Response(
              jsonEncode(
                request.url.path.endsWith('/staff/me')
                    ? [
                        {
                          ...assignment('A', role: 'photographer').data,
                          if (ended && !endedByDate) 'phase': 'past',
                          if (ended && endedByDate) ...{
                            'eventDate': '2020-01-01',
                            'endDate': '2020-01-02',
                          },
                        },
                      ]
                    : {'total': 1},
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PhotoAnalyticsScreen(
            user: const UserEntity(
              username: 'photo',
              role: 'Photographer',
              token: 'test',
            ),
            remote: remote,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xem thống kê'));
      await tester.pumpAndSettle();
      ended = true;
      paths.clear();
      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(paths, ['/api/v1/event/staff/me']);
      expect(find.text('Giải A'), findsNothing);
      expect(find.text('Đã qua'), findsNothing);
      expect(find.text('Thống kê ảnh'), findsNothing);
      expect(
        find.textContaining('Chưa có phân công Photographer'),
        findsOneWidget,
      );
      expect(find.byTooltip('Mở menu RaceDay'), findsNothing);
      expect(find.byTooltip('Thông tin nhân sự'), findsOneWidget);
      expect(find.byTooltip('Đăng xuất'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'photographer chooses each session and returns to the list when an assignment is revoked',
    (tester) async {
      const user = UserEntity(
        id: 'photo-1',
        username: 'p',
        role: 'Photographer',
        token: 'test',
      );
      var rows = [
        assignment('A', phase: 'ongoing', role: 'photographer').data,
        assignment('B', role: 'photographer').data,
      ];
      final paths = <String>[];
      final remote = PhotoAnalyticsRemoteDataSource(
        token: 'test',
        client: ApiClient(
          client: MockClient((r) async {
            paths.add(r.url.path);
            return http.Response(
              jsonEncode(
                r.url.path.endsWith('/staff/me') ? rows : {'total': 1},
              ),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        ),
      );
      Future<void> show() async {
        await tester.pumpWidget(
          MaterialApp(
            home: PhotoAnalyticsScreen(user: user, remote: remote),
          ),
        );
        await tester.pumpAndSettle();
      }

      await show();
      expect(paths, ['/api/v1/event/staff/me']);
      expect(find.text('Giải A'), findsOneWidget);
      await tester.tap(find.text('Xem thống kê').first);
      await tester.pumpAndSettle();
      expect(paths, hasLength(8));
      expect(paths.skip(1).every((p) => p.contains('/A/')), isTrue);
      await tester.pumpWidget(const SizedBox());
      paths.clear();
      await show();
      expect(paths, ['/api/v1/event/staff/me']);
      expect(find.text('Thống kê ảnh'), findsNothing);
      await tester.tap(find.text('Xem thống kê').first);
      await tester.pumpAndSettle();
      rows = [rows.last];
      paths.clear();
      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(paths, ['/api/v1/event/staff/me']);
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        isNull,
      );
      expect(find.textContaining('không còn được phân công'), findsOneWidget);
      expect(find.text('Giải B'), findsOneWidget);
      await tester.tap(find.text('Xem thống kê'));
      await tester.pumpAndSettle();
      expect(paths.last, contains('/B/'));
      paths.clear();
      await tester.tap(find.byTooltip('Mở menu RaceDay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn giải khác'));
      await tester.pumpAndSettle();
      expect(paths, isEmpty);
      expect(find.text('Giải được phân công'), findsOneWidget);
      expect(find.text('Thống kê ảnh'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
