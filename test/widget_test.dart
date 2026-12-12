import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_mobile/core/theme/app_theme.dart';
import 'package:staff_mobile/features/authentication/domain/entities/user_entity.dart';
import 'package:staff_mobile/features/authentication/presentation/screens/login_screen.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_input.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_repository.dart';
import 'package:staff_mobile/features/check_in/presentation/controller/check_in_controller.dart';
import 'package:staff_mobile/features/check_in/presentation/screens/check_in_screen.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_screen.dart';

class FakeRepository implements CheckInRepository {
  bool duplicate = false;
  int checkInCalls = 0;
  int kitConfirmCalls = 0;
  final loadedEventIds = <String>[];
  List<StaffAssignment> assignedEvents = [
    StaffAssignment({
      'eventId': 'event-1',
      'eventName': 'RaceDay Marathon',
      'role': 'race-staff',
      'status': 'active',
      'stationLabel': 'Quầy 1',
    }),
    StaffAssignment({
      'eventId': 'event-2',
      'eventName': 'RaceDay Trail',
      'role': 'race-staff',
      'status': 'active',
    }),
    StaffAssignment({
      'eventId': 'event-3',
      'eventName': 'Photographer only',
      'role': 'photographer',
      'status': 'active',
    }),
    StaffAssignment({
      'eventId': 'event-4',
      'eventName': 'Inactive assignment',
      'role': 'race-staff',
      'status': 'inactive',
    }),
  ];
  @override
  Future<Loaded<List<StaffAssignment>>> assignments() async =>
      Loaded(assignedEvents);
  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async {
    loadedEventIds.add(eventId);
    return Loaded([
      CheckInEntry({
        'registrationId': 'r1',
        'bibNumber': '000123',
        'fullName': 'Nguyễn An',
        'status': 'confirmed',
        'checkedIn': false,
        'distanceLabel': '10 KM',
      }),
    ]);
  }

  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    'registrationId': 'r1',
    'eventId': input.eventId,
    'bibNumber': input.bib,
    'fullName': 'Nguyễn An',
    'idNumber': '079123456789',
    'status': 'confirmed',
    'checkedIn': duplicate,
    'checkedInAtUtc': duplicate ? '2026-10-22T02:30:00Z' : null,
    'distanceLabel': '10 KM',
  });
  @override
  Future<CheckInResult> checkIn(CheckInInput input) async {
    checkInCalls++;
    return CheckInResult({
      'registrationId': 'r1',
      'eventId': input.eventId,
      'bibNumber': input.bib,
      'fullName': 'Nguyễn An',
      'status': 'confirmed',
      'alreadyCheckedIn': duplicate,
      'checkedInAtUtc': '2026-10-22T02:30:00Z',
      'distanceLabel': '10 KM',
    });
  }

  @override
  Future<DateTime> confirmKit(String eventId, String registrationId) async {
    kitConfirmCalls++;
    return DateTime.parse('2026-10-22T02:31:00Z');
  }

  @override
  Future<List<PendingCheckIn>> pending() async => [];
  @override
  Future<bool> synchronize(Set<String> activeEventIds) async => true;
}

void main() {
  testWidgets('Login starts empty and validates missing credentials', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.lightTheme, home: const LoginScreen()),
    );
    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields.every((f) => f.controller!.text.isEmpty), true);
    await tester.tap(find.text('Đăng nhập'));
    await tester.pump();
    expect(
      find.text('Vui lòng nhập tên đăng nhập hoặc email.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Staff chooses an assigned event before check-in and can return or switch events',
    (tester) async {
      final repository = FakeRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: StaffScreen(
            user: const UserEntity(
              username: 'staff',
              role: 'Race-staff',
              token: 'demo-token',
            ),
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Marathon'), findsOneWidget);
      expect(find.text('RaceDay Trail'), findsOneWidget);
      expect(find.text('Quét QR vé runner'), findsNothing);
      expect(find.text('Thống kê ảnh'), findsNothing);
      expect(find.text('Photographer only'), findsNothing);
      expect(find.text('Giải được phân công'), findsOneWidget);
      expect(find.text('Inactive assignment'), findsNothing);
      expect(repository.loadedEventIds, isEmpty);

      await tester.tap(find.text('Vào check-in').first);
      await tester.pumpAndSettle();
      expect(find.text('Quét QR vé runner'), findsOneWidget);
      expect(repository.loadedEventIds, ['event-1']);
      await tester.tap(find.byTooltip('Chọn giải'));
      await tester.pumpAndSettle();
      expect(find.text('Giải được phân công'), findsOneWidget);
      expect(find.text('Quét QR vé runner'), findsNothing);
      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(find.text('Quét QR vé runner'), findsNothing);
      expect(repository.loadedEventIds, ['event-1']);
      await tester.tap(find.text('Vào check-in').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Mở menu RaceDay'));
      await tester.pumpAndSettle();
      expect(find.text('Nhân sự giải chạy'), findsOneWidget);
      expect(find.text('Photographer only'), findsNothing);
      await tester.tap(find.text('RaceDay Trail'));
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Trail'), findsOneWidget);
      expect(find.text('RaceDay Marathon'), findsNothing);

      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Trail'), findsOneWidget);
    },
  );

  testWidgets('Even one assignment requires choosing the event', (
    tester,
  ) async {
    final repository = FakeRepository();
    repository.assignedEvents = [repository.assignedEvents.first];
    await tester.pumpWidget(
      MaterialApp(
        home: StaffScreen(
          user: const UserEntity(
            username: 'staff',
            role: 'Race-staff',
            token: 'demo-token',
          ),
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Giải được phân công'), findsOneWidget);
    expect(find.text('Vào check-in'), findsOneWidget);
    expect(repository.loadedEventIds, isEmpty);
    await tester.tap(find.text('Vào check-in'));
    await tester.pumpAndSettle();
    expect(find.text('Quét QR vé runner'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Giải được phân công'), findsOneWidget);
    expect(find.text('Quét QR vé runner'), findsNothing);
  });

  testWidgets(
    'Staff without assignments sees guidance and cannot enter check-in',
    (tester) async {
      final repository = FakeRepository()..assignedEvents = [];
      await tester.pumpWidget(
        MaterialApp(
          home: StaffScreen(
            user: const UserEntity(
              username: 'staff',
              role: 'Race-staff',
              token: 'demo-token',
            ),
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Chưa có phân công Staff.'), findsOneWidget);
      expect(find.text('Vào check-in'), findsNothing);
      expect(repository.loadedEventIds, isEmpty);
    },
  );

  testWidgets(
    'Narrow screen manual check-in shows runner and duplicate result',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeRepository();
      final controller = CheckInController(repository);
      await controller.refresh();
      await controller.select(controller.assignments.first);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(body: CheckInScreen(controller: controller)),
        ),
      );
      expect(find.text('Nhân sự giải chạy · Quầy 1'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Số BIB'),
        '000123',
      );
      await tester.tap(find.text('Tra cứu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CCCD: 079123456789'), findsOneWidget);
      expect(find.textContaining('BIB: 000123'), findsOneWidget);
      expect(repository.checkInCalls, 0);
      expect(repository.kitConfirmCalls, 0);
      expect(find.text('Xác nhận đã nhận kit'), findsNothing);
      expect(controller.entries.single.checkedIn, false);
      await tester.ensureVisible(find.text('Verify check-in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verify check-in'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check-in thành công'), findsOneWidget);
      expect(repository.checkInCalls, 1);
      expect(controller.entries.single.checkedIn, true);
      expect(controller.entries.single.kitCollected, false);
      expect(find.textContaining('BIB 000123 · Nguyễn An'), findsOneWidget);
      final confirmKit = find.text('Xác nhận đã nhận kit').first;
      await tester.ensureVisible(confirmKit);
      await tester.pumpAndSettle();
      await tester.tap(confirmKit);
      await tester.pumpAndSettle();
      expect(repository.kitConfirmCalls, 1);
      expect(controller.entries.single.kitCollected, true);
      expect(controller.lastResult!.kitCollected, true);
      expect(find.text('Xác nhận đã nhận kit'), findsNothing);
      repository.duplicate = true;
      await tester.enterText(
        find.widgetWithText(TextField, 'Số BIB'),
        '000123',
      );
      await tester.ensureVisible(find.text('Tra cứu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tra cứu'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Đã check-in trước đó'), findsOneWidget);
      expect(find.text('Verify check-in'), findsNothing);
      expect(repository.checkInCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
}
