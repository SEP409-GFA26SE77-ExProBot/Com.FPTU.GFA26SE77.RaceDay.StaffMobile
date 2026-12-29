import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/errors/app_exceptions.dart';
import 'package:staff_mobile/core/theme/app_theme.dart';
import 'package:staff_mobile/features/check_in/data/datasources/check_in_remote_data_source.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/presentation/controller/check_in_controller.dart';
import 'package:staff_mobile/features/check_in/presentation/screens/kit_support_screen.dart';
import 'widget_test.dart' show FakeRepository, KitCameraFixture;

class _Remote extends CheckInRemoteDataSource {
  int calls = 0;
  bool fail = false;
  String? outcome;
  Uint8List? photo;
  Json row = {
    'registrationId': 'r1',
    'bibNumber': '000123',
    'fullName': 'Nguyễn An',
    'status': 'pending',
    'distanceLabel': '10 KM',
    'note': 'Thiếu áo',
    'reportedAtUtc': '2026-12-29T01:00:00Z',
    'kitCollectedAtUtc': '2026-12-29T00:30:00Z',
  };
  @override
  Future<List<Json>> kitSupport(String eventId) async => [row];
  @override
  Future<Json> resolveKitSupport(
    String eventId,
    String registrationId,
    String outcome,
    String note, {
    Uint8List? photo,
  }) async {
    calls++;
    if (fail) throw NetworkException('Mất kết nối. Vui lòng thử lại.');
    this.outcome = outcome;
    this.photo = photo;
    row = {
      ...row,
      'status': 'resolved',
      'outcome': outcome,
      'resolutionNote': note,
      'resolvedAtUtc': '2026-12-29T02:00:00Z',
      'resolvedByName': 'Staff A',
    };
    return row;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final width in [320.0, 768.0]) {
    for (final outcome in ['verified', 'supplemented', 'other']) {
      testWidgets('Kit support $outcome at width $width', (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final remote = _Remote();
        final controller = CheckInController(FakeRepository());
        await controller.refresh();
        await controller.select(controller.assignments.first);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: KitSupportScreen(
                assignment: controller.selected!,
                controller: controller,
                remote: remote,
                imagePicker: KitCameraFixture(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Chờ xử lý (1)'), findsOneWidget);
        final entry = find.text('BIB 000123 · Nguyễn An');
        await tester.scrollUntilVisible(
          entry,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(entry);
        await tester.pumpAndSettle();
        if (outcome != 'verified') {
          await tester.tap(find.byType(DropdownButtonFormField<String>));
          await tester.pumpAndSettle();
          await tester.tap(find.text(kitSupportOutcomes[outcome]!).last);
          await tester.pumpAndSettle();
        }
        final confirm = find.widgetWithText(FilledButton, 'Hoàn tất xử lý');
        final retryNetwork = width == 320 && outcome == 'verified';
        if (retryNetwork) {
          remote.fail = true;
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(find.text('Mất kết nối. Vui lòng thử lại.'), findsOneWidget);
          expect(remote.row['status'], 'pending');
          remote.fail = false;
        }
        if (outcome == 'other') {
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(find.text('Vui lòng ghi rõ kết quả xử lý.'), findsOneWidget);
          expect(remote.calls, 0);
          await tester.enterText(
            find.widgetWithText(TextField, 'Ghi chú kết quả (bắt buộc)'),
            'Đã đối chiếu tại quầy',
          );
        }
        if (outcome == 'supplemented') {
          expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
          await tester.ensureVisible(find.text('Chụp ảnh bổ sung'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Chụp ảnh bổ sung'));
          await tester.pumpAndSettle();
        }
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(remote.calls, retryNetwork ? 2 : 1);
        expect(remote.outcome, outcome);
        expect(remote.photo?.isNotEmpty ?? false, outcome == 'supplemented');
        expect(find.text('Chờ xử lý (0)'), findsOneWidget);
        await tester.tap(find.text('Đã xử lý (1)'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          entry,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(entry);
        await tester.pumpAndSettle();
        expect(find.text('Yêu cầu đã xử lý'), findsOneWidget);
        expect(find.text('Nhân sự xử lý: Staff A'), findsOneWidget);
        expect(find.text('Hoàn tất xử lý'), findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
      });
    }
  }
}
