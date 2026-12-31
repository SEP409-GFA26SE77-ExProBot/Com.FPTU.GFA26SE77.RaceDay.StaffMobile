import 'duty_fixture.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/errors/app_exceptions.dart';
import 'package:staff_mobile/core/network/api_client.dart';
import 'package:staff_mobile/features/authentication/data/datasources/auth_local_data_source.dart';
import 'package:staff_mobile/features/authentication/data/models/user_model.dart';
import 'package:staff_mobile/features/check_in/data/datasources/check_in_remote_data_source.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_repository.dart';
import 'package:staff_mobile/features/check_in/domain/staff_athlete.dart';
import 'package:staff_mobile/features/check_in/presentation/controller/check_in_controller.dart';
import 'package:staff_mobile/features/check_in/presentation/screens/staff_athlete_profile.dart';
import 'package:staff_mobile/features/check_in/presentation/screens/staff_athletes_screen.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_screen.dart';
import 'package:staff_mobile/shared/widgets/staff_layout.dart';
import 'package:staff_mobile/shared/widgets/workspace_scaffold.dart';

class _Session implements AuthLocalDataSource {
  @override
  Future<UserModel?> getSavedUser() async => const UserModel(
    id: 's1',
    username: 'staff',
    role: 'Race-staff',
    token: 'staff-token',
  );
  @override
  Future<void> saveUser(UserModel user) async {}
  @override
  Future<void> clearUserSession() async {}
}

class _Assignments implements CheckInRepository {
  List<StaffAssignment> rows = [
    StaffAssignment({
      'eventId': 'E',
      'eventName': 'Race',
      'role': 'race-staff',
      'status': 'active',
    }),
  ];
  @override
  Future<Loaded<List<StaffAssignment>>> assignments() async => Loaded(rows);
  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async =>
      const Loaded([]);
  @override
  Future<List<PendingCheckIn>> pending() async => [];
  @override
  Future<bool> synchronize(Set<String> activeEventIds) async => true;
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Unexpected mutation');
}

Json athlete(
  int index, {
  String distance = 'd1',
  String status = 'confirmed',
}) => {
  'id': 'r$index',
  'distanceId': distance,
  'distanceLabel': distance == 'd1' ? '10 km' : '21 km',
  'fullName': 'Runner $index',
  'bibNumber': index.toString().padLeft(4, '0'),
  'status': status,
  'checkedInAtUtc': index.isEven ? '2026-12-15T01:00:00Z' : null,
  'medicalCodes': null,
};
Json profile(Json row) => {
  ...row,
  'registrationId': row['id'],
  'eventId': 'E',
  'runnerName': row['fullName'],
  'emergencyContactName': 'Người thân',
  'emergencyContactPhone': '0900123456',
  'emergencyContactRelationship': 'Anh trai',
  'phone': '0900999888',
  'email': 'runner@example.com',
  'idNumber': '001234567890',
  'dateOfBirth': '2000-01-02',
  'gender': 'male',
  'bloodType': 'O+',
  'medicalCodes': ['asthma', 'injury'],
  'shirtSize': 'M',
  'healthCertFileName': 'Giấy khám.pdf',
  'healthCertUrl': '/uploads/health.pdf',
  'waiverAccepted': true,
  'waiverAcceptedAtUtc': '2026-12-01T01:00:00Z',
};
http.Response response(Object body, [int code = 200]) => http.Response(
  jsonEncode(body),
  code,
  headers: {'content-type': 'application/json; charset=utf-8'},
);
CheckInRemoteDataSource remote(
  FutureOr<http.Response> Function(http.Request) handler,
) => CheckInRemoteDataSource(
  session: _Session(),
  client: ApiClient(client: MockClient((r) async => handler(r))),
);
Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<CheckInController> showRoster(
  WidgetTester tester,
  CheckInRemoteDataSource api, {
  CheckInRepository? assignments,
}) async {
  final c = CheckInController(assignments ?? _Assignments());
  await c.refresh();
  await c.select(c.assignments.first);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StaffAthletesScreen(
          assignment: c.selected!,
          controller: c,
          remote: api,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'API_URL=https://api.test');
  });

  test(
    'roster and profile use authenticated read-only APIs and disambiguate BIB by distance',
    () async {
      final row = athlete(1, distance: 'd2');
      final calls = <String>[];
      final api = remote((r) {
        expect(r.method, 'GET');
        expect(r.headers['authorization'], 'Bearer staff-token');
        calls.add(r.url.path);
        if (r.url.path.endsWith('/registrations')) {
          return response([row, athlete(2, status: 'pending_approval')]);
        }
        expect(r.url.queryParameters, {
          'bibNumber': '0001',
          'distanceId': 'd2',
        });
        return response(profile(row));
      });
      final roster = await api.athletes('E');
      expect(roster, hasLength(2));
      expect(
        (await api.athleteProfile('E', roster.first))['emergencyContactPhone'],
        '0900123456',
      );
      expect(calls, [
        '/api/v1/event/organizer/E/registrations',
        '/api/v1/event/staff/events/E/emergency-contact',
      ]);
    },
  );

  for (final field in [
    'eventId',
    'registrationId',
    'distanceId',
    'bibNumber',
  ]) {
    test('profile rejects a response for a different $field', () async {
      final row = athlete(1);
      final api = remote((_) => response({...profile(row), field: 'wrong'}));
      await expectLater(
        api.athleteProfile('E', StaffAthlete(row)),
        throwsA(isA<AppException>()),
      );
    });
  }
  for (final status in [401, 403, 404, 409]) {
    test(
      'profile HTTP $status is surfaced without using cached contacts',
      () async {
        var calls = 0;
        final api = remote((_) {
          calls++;
          return response({'error': 'Không được phép tra cứu.'}, status);
        });
        await expectLater(
          api.athleteProfile('E', StaffAthlete(athlete(1))),
          throwsA(isA<AppException>()),
        );
        expect(calls, 1);
      },
    );
  }
  test(
    'pending or BIB-less runners do not trigger private profile lookup',
    () async {
      final api = remote(
        (_) => throw StateError('Must not request private data'),
      );
      for (final row in [
        athlete(1, status: 'pending_approval'),
        {...athlete(1), 'bibNumber': null},
      ]) {
        await expectLater(
          api.athleteProfile('E', StaffAthlete(row)),
          throwsA(isA<AppException>()),
        );
      }
    },
  );
  test(
    'roster filters compose, search ignores Vietnamese accents, and BIB sorting is numeric',
    () {
      final rows = [
        StaffAthlete(athlete(10)),
        StaffAthlete({...athlete(2), 'fullName': 'Nguyễn Đăng'}),
        StaffAthlete(athlete(1, distance: 'd2')),
      ];
      expect(filterStaffAthletes(rows).map((r) => r.id), ['r1', 'r2', 'r10']);
      expect(
        filterStaffAthletes(rows, distanceId: 'd1', checkIn: 'in'),
        hasLength(2),
      );
      expect(filterStaffAthletes(rows, query: 'nguyen dang').single.id, 'r2');
      expect(filterStaffAthletes(rows, query: '0001').single.id, 'r1');
      expect(filterStaffAthletes(rows, query: 'khongco'), isEmpty);
      expect(staffPhoneUri('0900 123 456').toString(), 'tel:0900123456');
      expect(
        staffDocumentUri('/uploads/health.pdf').toString(),
        'https://api.test/uploads/health.pdf',
      );
      expect(staffDocumentUri('javascript:alert(1)'), isNull);
    },
  );

  testWidgets(
    'roster paginates, resets page on filters and safely refreshes a selected distance',
    (tester) async {
      final rows = List.generate(
        23,
        (i) => athlete(i + 1, distance: i < 20 ? 'd1' : 'd2'),
      );
      var fail = false;
      final c = await showRoster(
        tester,
        remote(
          (_) => fail
              ? response({'error': 'Mất quyền truy cập.'}, 403)
              : response(rows),
        ),
      );
      expect(find.text('23 / 23 VĐV'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byTooltip('Trang sau'),
        500,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(tester, find.byTooltip('Trang sau'));
      expect(find.byKey(const ValueKey('athlete:r21')), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('21 km').last);
      await tester.pumpAndSettle();
      expect(find.text('3 / 23 VĐV'), findsOneWidget);
      await tester
          .widget<RefreshIndicator>(find.byType(RefreshIndicator))
          .onRefresh();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('3 / 23 VĐV'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '0022');
      await tester.pumpAndSettle();
      expect(find.text('1 / 23 VĐV'), findsOneWidget);
      await tap(tester, find.text('Xóa bộ lọc'));
      expect(find.text('23 / 23 VĐV'), findsOneWidget);
      fail = true;
      await tap(tester, find.text('Làm mới danh sách'));
      expect(find.text('Mất quyền truy cập.'), findsOneWidget);
      expect(find.text('23 / 23 VĐV'), findsNothing);
      fail = false;
      await tap(tester, find.text('Thử lại'));
      expect(find.text('23 / 23 VĐV'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'profile validates the selected runner and opens the emergency dialer with the original phone number',
    (tester) async {
      final row = athlete(1, distance: 'd2');
      String? launched;
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'launch') {
          launched = (call.arguments as Map)['url'] as String;
        }
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final c = await showRoster(
        tester,
        remote(
          (r) => response(
            r.url.path.endsWith('/registrations') ? [row] : profile(row),
          ),
        ),
      );
      await tap(tester, find.byKey(const ValueKey('athlete:r1')));
      expect(find.text('0900123456'), findsOneWidget);
      expect(find.text('Anh trai'), findsOneWidget);
      await tap(tester, find.text('Gọi liên hệ khẩn cấp'));
      expect(launched, 'tel:0900123456');
      await tester.scrollUntilVisible(
        find.text('Hen suyễn, Chấn thương'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Hen suyễn, Chấn thương'), findsOneWidget);
      await tap(tester, find.byTooltip('Đóng hồ sơ'));
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'BIB stands out in the roster and the profile, and the waiver section is gone',
    (tester) async {
      final row = athlete(1);
      final c = await showRoster(
        tester,
        remote(
          (r) => response(
            r.url.path.endsWith('/registrations')
                ? [
                    row,
                    {...athlete(2), 'bibNumber': null},
                  ]
                : profile(row),
          ),
        ),
      );
      expect(find.widgetWithText(StaffBib, '0001'), findsOneWidget);
      expect(find.widgetWithText(StaffBib, 'Chưa có BIB'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('athlete:r1')));
      final plate = find.descendant(
        of: find.byType(StaffAthleteProfile),
        matching: find.widgetWithText(StaffBib, '0001'),
      );
      expect(tester.widget<StaffBib>(plate).large, isTrue);
      expect(find.text('Áo thi đấu'), findsOneWidget);
      expect(find.text('Đăng ký và cam kết'), findsNothing);
      expect(find.text('Miễn trừ trách nhiệm'), findsNothing);
      await tap(tester, find.byTooltip('Đóng hồ sơ'));
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'mismatched profile hides private details, then a valid retry can display them',
    (tester) async {
      final row = athlete(1);
      var wrong = true;
      final api = remote(
        (_) => response({
          ...profile(row),
          if (wrong) 'registrationId': 'another-runner',
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StaffAthleteProfile(
              athlete: StaffAthlete(row),
              eventId: 'E',
              remote: api,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0900123456'), findsNothing);
      expect(find.textContaining('Hồ sơ không khớp'), findsOneWidget);
      wrong = false;
      await tap(tester, find.text('Thử lại hồ sơ'));
      expect(find.text('0900123456'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'revoked assignment hides an open profile and ignores its delayed response',
    (tester) async {
      final row = athlete(1);
      final result = Completer<http.Response>();
      final assignments = _Assignments();
      final c = await showRoster(
        tester,
        remote(
          (r) => r.url.path.endsWith('/registrations')
              ? response([row])
              : result.future,
        ),
        assignments: assignments,
      );
      await tester.tap(find.byKey(const ValueKey('athlete:r1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      assignments.rows = [];
      await c.refresh();
      await tester.pumpAndSettle();
      result.complete(response(profile(row)));
      await tester.pumpAndSettle();
      expect(find.text('0900123456'), findsNothing);
      expect(
        find.textContaining('Phân công hoặc giải đang chọn đã thay đổi'),
        findsOneWidget,
      );
      await tap(tester, find.byTooltip('Đóng hồ sơ'));
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'staff menu opens the athlete roster and returns to check-in for the same event',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StaffScreen(
            tracking: dutyTrackingFixture(),
            user: const UserModel(
              id: 'staff',
              username: 'staff',
              role: 'Race-staff',
              token: 'test',
            ),
            repository: _Assignments(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Vào check-in'));
      await tap(tester, find.byTooltip('Mở menu RaceDay'));
      bool isOpen(String label) => tester
          .widget<ListTile>(find.widgetWithText(ListTile, label))
          .selected;
      expect(isOpen('Check-in runner'), isTrue);
      expect(isOpen('Danh sách VĐV'), isFalse);
      final roster = find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Danh sách VĐV'),
      );
      await tester.scrollUntilVisible(
        roster,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, roster);
      expect(find.byType(StaffAthletesScreen), findsOneWidget);
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        'E',
      );
      await tap(tester, find.byTooltip('Mở menu RaceDay'));
      expect(isOpen('Check-in runner'), isFalse);
      expect(isOpen('Danh sách VĐV'), isTrue);
      final checkIn = find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Check-in runner'),
      );
      await tester.scrollUntilVisible(
        checkIn,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, checkIn);
      expect(find.byType(StaffAthletesScreen), findsNothing);
      expect(find.text('Quét QR vé runner'), findsOneWidget);
      expect(
        tester
            .widget<WorkspaceScaffold>(find.byType(WorkspaceScaffold))
            .selectedEventId,
        'E',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('roster fits a narrow phone with larger text', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = CheckInController(_Assignments());
    await c.refresh();
    await c.select(c.assignments.first);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(1.6)),
              child: StaffAthletesScreen(
                assignment: c.selected!,
                controller: c,
                remote: remote((_) => response([athlete(1)])),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  });
}
