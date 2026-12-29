import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/theme/app_theme.dart';
import 'package:staff_mobile/features/authentication/domain/entities/user_entity.dart';
import 'package:staff_mobile/features/staff/presentation/screens/staff_screen.dart';
import 'duty_fixture.dart';
import 'widget_test.dart' show FakeRepository;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final width in [320.0, 768.0]) {
    testWidgets(
      'Staff must scan the organizer QR before runner operations at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final api = DutyApiFixture(active: false);
        final tracking = dutyTrackingFixture(api: api);
        final repo = FakeRepository();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: StaffScreen(
              user: const UserEntity(
                username: 'staff',
                role: 'Race-staff',
                token: 'test',
              ),
              repository: repo,
              tracking: tracking,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vào check-in').first);
        await tester.pumpAndSettle();
        expect(find.text('Quét QR vé runner'), findsNothing);
        expect(repo.loadedEventIds, isEmpty);
        await tester.tap(find.byTooltip('Mở menu RaceDay'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<ListTile>(find.widgetWithText(ListTile, 'Danh sách VĐV'))
              .enabled,
          isFalse,
        );
        expect(
          tester
              .widget<ListTile>(
                find.widgetWithText(ListTile, 'Check-in runner'),
              )
              .enabled,
          isFalse,
        );
        expect(
          tester
              .widget<ListTile>(find.widgetWithText(ListTile, 'Báo cáo'))
              .enabled,
          isFalse,
        );
        tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Quét QR của BTC'));
        await tester.pumpAndSettle();
        final scanner = tester.widget<MobileScanner>(
          find.byType(MobileScanner),
        );
        scanner.onDetect!(
          BarcodeCapture(
            barcodes: [
              Barcode(format: BarcodeFormat.qrCode, rawValue: 'organizer-code'),
            ],
          ),
        );
        await tester.pumpAndSettle();
        expect(api.active, isTrue);
        expect(tracking.checkedIn, isTrue);
        expect(find.text('Quét QR vé runner'), findsOneWidget);
        expect(repo.loadedEventIds, ['event-1']);
        await tester.tap(find.byTooltip('Mở menu RaceDay'));
        await tester.pumpAndSettle();
        final toggle = find.byType(SwitchListTile);
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        expect(api.active, isFalse);
        expect(tracking.enabled, isFalse);
        expect(tracking.checkedIn, isFalse);
        tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
        await tester.pumpAndSettle();
        expect(find.text('Quét QR vé runner'), findsNothing);
        expect(find.text('Quét QR của BTC'), findsOneWidget);
        expect(repo.checkInCalls, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  test(
    'attendance is independent of GPS and checkout retries after a network failure',
    () async {
      final api = DutyApiFixture();
      final tracking = dutyTrackingFixture(api: api);
      tracking.selectEvent('A', sendsGps: false);
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isTrue);
      expect(tracking.enabled, isFalse);
      await tracking.start();
      expect(tracking.enabled, isTrue);
      api.unavailable = true;
      await tracking.checkOut();
      expect(tracking.checkedIn, isFalse);
      expect(tracking.enabled, isFalse);
      expect(tracking.checkoutPending, isTrue);
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isFalse);
      api.unavailable = false;
      await tracking.refreshDuty();
      expect(tracking.checkoutPending, isFalse);
      expect(api.active, isFalse);
      tracking.dispose();
    },
  );

  test('stale status response cannot unlock after checkout', () async {
    final api = _DelayedDuty();
    final tracking = dutyTrackingFixture(api: api);
    tracking.selectEvent('A', sendsGps: false);
    final refresh = tracking.refreshDuty();
    await tracking.checkOut();
    api.response.complete(true);
    await refresh;
    expect(tracking.checkedIn, isFalse);
    expect(tracking.enabled, isFalse);
    tracking.dispose();
  });

  test(
    'a status response from another event cannot unlock the current event',
    () async {
      final api = _DelayedDuty();
      final tracking = dutyTrackingFixture(api: api);
      tracking.selectEvent('A', sendsGps: false);
      final refresh = tracking.refreshDuty();
      tracking.selectEvent('B', sendsGps: false);
      api.response.complete(true);
      await refresh;
      expect(tracking.eventId, 'B');
      expect(tracking.checkedIn, isFalse);
      tracking.dispose();
    },
  );

  test(
    'unverified attendance stays locked until the server can confirm it',
    () async {
      final api = DutyApiFixture();
      final tracking = dutyTrackingFixture(api: api);
      tracking.selectEvent('A', sendsGps: false);
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isTrue);
      api.unavailable = true;
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isFalse);
      api.unavailable = false;
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isTrue);
      expect(tracking.status, 'Đã check-in nhân sự.');
      api.active = false;
      await tracking.refreshDuty();
      expect(tracking.checkedIn, isFalse);
      tracking.dispose();
    },
  );

  test(
    'GPS permission denial does not undo confirmed staff attendance',
    () async {
      const channel = MethodChannel('flutter.baseflow.com/geolocator');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'isLocationServiceEnabled') return true;
            if (call.method == 'checkPermission' ||
                call.method == 'requestPermission') {
              return 0;
            }
            return null;
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final tracking = dutyTrackingFixture();
      tracking.lifecycle(AppLifecycleState.paused);
      tracking.selectEvent('A');
      await tracking.refreshDuty();
      tracking.lifecycle(AppLifecycleState.resumed);
      await tracking.start();
      expect(tracking.checkedIn, isTrue);
      expect(tracking.enabled, isFalse);
      expect(tracking.status, contains('Cấp quyền vị trí'));
      tracking.dispose();
    },
  );
}

class _DelayedDuty extends DutyApiFixture {
  final response = Completer<bool>();
  @override
  Future<bool> isCheckedIn(String eventId) => response.future;
}
