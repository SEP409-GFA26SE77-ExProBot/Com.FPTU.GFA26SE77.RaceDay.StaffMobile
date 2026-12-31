import 'duty_fixture.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/errors/app_exceptions.dart';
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
  List<int>? kitPhoto;
  AppException? kitPhotoError;
  final photoRequests = <String>[];

  @override
  Future<Uint8List> kitPhotoBytes(String registrationId) async {
    photoRequests.add(registrationId);
    if (kitPhotoError case final error?) throw error;
    return Uint8List.fromList(kitPhoto ?? []);
  }

  @override
  Future<Uint8List> identityPhotoBytes(String registrationId) =>
      throw UnimplementedError();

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
  Future<Loaded<List<CheckInEntry>>> groupMembers(
    String eventId,
    String groupId,
  ) async => const Loaded([]);

  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    'registrationId': 'r1',
    'eventId': input.eventId,
    'bibNumber': input.offlineBib,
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
      'bibNumber': input.offlineBib,
      'fullName': 'Nguyễn An',
      'status': 'confirmed',
      'alreadyCheckedIn': duplicate,
      'checkedInAtUtc': '2026-10-22T02:30:00Z',
      'distanceLabel': '10 KM',
    });
  }

  @override
  Future<DateTime> confirmKit(
    String eventId,
    String registrationId, {
    Json? handover,
  }) async {
    kitConfirmCalls++;
    kitPhoto = handover?['photo'] as List<int>?;
    return DateTime.parse('2026-10-22T02:31:00Z');
  }

  @override
  Future<List<PendingCheckIn>> pending() async => [];
  @override
  Future<bool> synchronize(Set<String> activeEventIds) async => true;
}

class CollectedKitFixture extends FakeRepository {
  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async => Loaded([
    for (final row in (await super.entries(eventId)).value)
      CheckInEntry({
        ...row.data,
        'checkedIn': true,
        'kitCollectedAtUtc': '2026-10-22T02:31:00Z',
      }),
  ]);
}

class GroupRepositoryFixture extends FakeRepository {
  final members = [
    {
      'registrationId': 'r1',
      'bibNumber': '000123',
      'fullName': 'Nguyễn An',
      'status': 'confirmed',
      'checkedIn': false,
      'groupId': 'g1',
      'isProxy': false,
    },
    {
      'registrationId': 'r2',
      'bibNumber': '000124',
      'fullName': 'Nguyễn Bình',
      'status': 'confirmed',
      'checkedIn': false,
      'groupId': 'g1',
      'isProxy': true,
    },
    {
      'registrationId': 'r3',
      'bibNumber': '',
      'fullName': 'Người chờ duyệt',
      'status': 'pending_approval',
      'checkedIn': false,
      'groupId': 'g1',
      'isProxy': true,
    },
  ];
  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async =>
      Loaded(members.take(2).map(CheckInEntry.new).toList());
  @override
  Future<Loaded<List<CheckInEntry>>> groupMembers(
    String eventId,
    String groupId,
  ) async => Loaded(members.map(CheckInEntry.new).toList());
  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    ...members.firstWhere((m) => m['bibNumber'] == input.bib),
    'eventId': input.eventId,
  });
  @override
  Future<CheckInResult> checkIn(CheckInInput input) async {
    checkInCalls++;
    final member = members.firstWhere((m) => m['bibNumber'] == input.bib);
    member['checkedIn'] = true;
    return CheckInResult({
      ...member,
      'eventId': input.eventId,
      'checkedInAtUtc': '2026-12-13T10:00:00Z',
    });
  }
}

class ClaimRepositoryFixture extends FakeRepository {
  Json? handover;
  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    ...(await super.preview(input)).data,
    'requiresTicketClaim': true,
    'canConfirmPresence': duplicate,
  });
  @override
  Future<DateTime> confirmKit(
    String eventId,
    String registrationId, {
    Json? handover,
  }) async {
    this.handover = handover;
    return super.confirmKit(eventId, registrationId, handover: handover);
  }
}

class IdentityRepositoryFixture extends FakeRepository {
  Json identity = const {
    'dateOfBirth': '1999-08-12',
    'gender': 'Female',
    'hasIdentityPhoto': true,
    'identityDocumentType': 'cccd',
    'isGuardianDocument': false,
    'identityQrRead': true,
    'identityMismatches': <String>[],
  };
  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP8zwACTGCSAQANHQEDgslx/wAAAABJRU5ErkJggg==',
  );
  AppException? photoError;
  final identityRequests = <String>[];

  @override
  Future<CheckInPreview> preview(CheckInInput input) async =>
      CheckInPreview({...(await super.preview(input)).data, ...identity});
  @override
  Future<Uint8List> identityPhotoBytes(String registrationId) async {
    identityRequests.add(registrationId);
    if (photoError case final error?) throw error;
    return photo;
  }
}

class LongRosterFixture extends IdentityRepositoryFixture {
  /// Chờ tới khi test cho máy chủ trả lời.
  Completer<void>? response;

  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async => Loaded([
    ...(await super.entries(eventId)).value,
    for (var i = 2; i <= 60; i++)
      CheckInEntry({
        'registrationId': 'r$i',
        'bibNumber': '$i'.padLeft(6, '0'),
        'fullName': 'Runner $i',
        'status': 'confirmed',
        'checkedIn': false,
        'distanceLabel': '10 KM',
      }),
  ]);

  @override
  Future<CheckInResult> checkIn(CheckInInput input) async {
    await response?.future;
    return super.checkIn(input);
  }
}

class KitCameraFixture extends ImagePicker {
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    expect(source, ImageSource.camera);
    return XFile.fromData(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP8zwACTGCSAQANHQEDgslx/wAAAABJRU5ErkJggg==',
      ),
    );
  }
}

class OfflineRepositoryFixture extends FakeRepository {
  PendingCheckIn? queued;

  @override
  Future<CheckInPreview> preview(CheckInInput input) async => CheckInPreview({
    ...(await super.preview(input)).data,
    'idNumber': null,
    'fromCache': true,
  });

  @override
  Future<CheckInResult> checkIn(CheckInInput input) async {
    final result = await super.checkIn(input);
    queued = PendingCheckIn({...result.data, 'bib': input.bib});
    return CheckInResult({
      ...result.data,
      'status': 'pending_sync',
      'fromCache': true,
    });
  }

  @override
  Future<List<PendingCheckIn>> pending() async => [?queued];
}

class FilteredRosterFixture extends FakeRepository {
  @override
  Future<Loaded<List<CheckInEntry>>> entries(String eventId) async => Loaded([
    for (final (bib, name, km, label, checkedIn) in [
      ('00101', 'An đã đến', 10, 'Road · 10K', true),
      ('00102', 'Bình chưa tới', null, 'Road · 10 KM', false),
      ('00103', 'Chi chờ mạng', 10, 'Trail · Ngắn', false),
      ('00104', 'Dũng chạy dài', 21.1, 'Trail · Dài', false),
      ('00105', 'Em chưa có cự ly', null, null, false),
    ])
      CheckInEntry({
        'registrationId': bib,
        'bibNumber': bib,
        'fullName': name,
        'status': 'confirmed',
        'checkedIn': checkedIn,
        'distanceKm': km,
        'distanceLabel': label,
      }),
  ]);

  @override
  Future<List<PendingCheckIn>> pending() async => [
    PendingCheckIn({
      'eventId': 'event-1',
      'registrationId': '00103',
      'bib': '00103',
      'fullName': 'Chi chờ mạng',
    }),
  ];
}

Future<CheckInController> openCheckIn(
  WidgetTester tester,
  FakeRepository repository,
) async {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  const camera = MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(camera, (call) async {
    if (call.method == 'state') return 2;
    if (call.method == 'request') return false;
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(camera, null));
  final controller = CheckInController(repository);
  addTearDown(controller.dispose);
  await controller.refresh();
  await controller.select(controller.assignments.first);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: Scaffold(body: CheckInScreen(controller: controller)),
    ),
  );
  return controller;
}

Future<void> tapVisible(WidgetTester tester, String label) async {
  final button = find.text(label).first;
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Future<void> readQr(WidgetTester tester, String raw) async {
  final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
  scanner.onDetect!(
    BarcodeCapture(
      barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: raw)],
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('Roster combines check-in status, distance and BIB search', (
    tester,
  ) async {
    await openCheckIn(tester, FilteredRosterFixture());
    tester.view.physicalSize = const Size(320, 1000);
    await tester.pumpAndSettle();

    Future<void> choose<T>(String label) async {
      final field = find.byType(DropdownButtonFormField<T>);
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await choose<double>('10 km');
    expect(find.text('Danh sách runner (3/5)'), findsOneWidget);

    await choose<EntryFilter>('Chưa check-in');
    expect(find.text('Danh sách runner (1/5)'), findsOneWidget);
    expect(find.text('Bình chưa tới'), findsOneWidget);
    expect(find.text('Chi chờ mạng'), findsNothing);

    final search = find.widgetWithText(TextField, 'Tìm theo tên hoặc BIB');
    await tester.ensureVisible(search);
    await tester.enterText(search, '00104');
    await tester.pumpAndSettle();
    expect(find.text('Danh sách runner (0/5)'), findsOneWidget);
    expect(find.text('Không có runner phù hợp.'), findsOneWidget);
    await choose<double>('21,1 km');
    expect(find.text('Dũng chạy dài'), findsOneWidget);

    await tester.ensureVisible(search);
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    await choose<double>('Tất cả cự ly');
    expect(find.text('Danh sách runner (3/5)'), findsOneWidget);

    await choose<EntryFilter>('Chờ đồng bộ');
    expect(find.text('Chi chờ mạng'), findsOneWidget);
    expect(find.text('Danh sách runner (1/5)'), findsOneWidget);

    await choose<EntryFilter>('Đã check-in');
    expect(find.text('An đã đến'), findsOneWidget);
    expect(find.text('Chưa nhận kit'), findsOneWidget);
    expect(find.text('Xác nhận đã nhận kit'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('QR lookup reveals the runner and staff controls the next scan', (
    tester,
  ) async {
    final repo = FakeRepository();
    final c = await openCheckIn(tester, repo);

    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, '000123');
    expect(find.text('BIB 000123 · Nguyễn An').hitTestable(), findsOneWidget);
    expect(repo.checkInCalls, 0);

    await tapVisible(tester, 'Huỷ');
    expect(c.preview, isNull);
    expect(c.entries.single.checkedIn, isFalse);
    expect(repo.checkInCalls, 0);

    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, '000123');
    await tapVisible(tester, 'Xác nhận check-in');
    expect(find.text('Check-in thành công').hitTestable(), findsOneWidget);
    expect(repo.checkInCalls, 1);

    repo.duplicate = true;
    await tapVisible(tester, 'Quét vé tiếp theo');
    await readQr(tester, '000123');
    expect(find.text('Đã check-in trước đó'), findsOneWidget);
    expect(find.textContaining('22/10/2026'), findsWidgets);
    expect(find.text('Xác nhận đã nhận kit'), findsWidgets);
    await tapVisible(tester, 'Quét vé tiếp theo');
    expect(find.byType(MobileScanner), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Đã check-in trước đó'), findsOneWidget);
    expect(repo.checkInCalls, 1);
  });

  testWidgets('Scanning a ticket QR waits for the staff to confirm', (
    tester,
  ) async {
    const ticket = '{"event_id":"event-1","bib":"000123","sig":"signed"}';
    final repo = FakeRepository();
    final c = await openCheckIn(tester, repo);

    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, ticket);
    expect(find.text('BIB 000123 · Nguyễn An').hitTestable(), findsOneWidget);
    expect(find.text('Check-in thành công'), findsNothing);
    expect(repo.checkInCalls, 0);

    await tapVisible(tester, 'Huỷ');
    expect(c.preview, isNull);
    expect(repo.checkInCalls, 0);

    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, ticket);
    await tapVisible(tester, 'Xác nhận check-in');
    expect(repo.checkInCalls, 1);
    expect(c.entries.single.checkedIn, isTrue);
    expect(find.text('Check-in thành công').hitTestable(), findsOneWidget);
    expect(find.textContaining('CCCD: 079123456789'), findsOneWidget);
    expect(find.text('Xác nhận check-in'), findsNothing);
    expect(find.text('Xác nhận đã nhận kit').first.hitTestable(), findsOneWidget);

    repo.duplicate = true;
    await tapVisible(tester, 'Quét vé tiếp theo');
    await readQr(tester, ticket);
    expect(find.text('Đã check-in trước đó'), findsOneWidget);
    expect(repo.checkInCalls, 1);
  });

  for (final size in const [Size(320, 640), Size(844, 390)]) {
    for (final fromQr in [true, false]) {
      testWidgets(
        'Confirm button stays on screen after a ${fromQr ? 'QR scan' : 'BIB lookup'} at $size',
        (tester) async {
          final repo = LongRosterFixture();
          await openCheckIn(tester, repo);
          tester.view.physicalSize = size;
          await tester.pumpAndSettle();
          if (fromQr) {
            await tapVisible(tester, 'Quét QR vé runner');
            await readQr(tester, '000123');
          } else {
            await tester.enterText(
              find.widgetWithText(TextField, 'Số BIB'),
              '000123',
            );
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pumpAndSettle();
          }
          final confirm = find.text('Xác nhận check-in').hitTestable();
          expect(
            find.text('BIB 000123 · Nguyễn An').hitTestable(),
            findsOneWidget,
          );
          expect(confirm, findsOneWidget);

          // Vẫn bấm được, và ghi rõ BIB nào, khi đã cuộn xa xuống danh sách.
          await tester.drag(find.byType(ListView), const Offset(0, -6000));
          await tester.pumpAndSettle();
          expect(find.text('BIB 000123 · Nguyễn An'), findsNothing);
          expect(
            find.text('Đang đối chiếu BIB 000123').hitTestable(),
            findsOneWidget,
          );
          expect(repo.checkInCalls, 0);
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(repo.checkInCalls, 1);
          expect(
            find.text('Check-in thành công').hitTestable(),
            findsOneWidget,
          );
          expect(find.text('Xác nhận check-in'), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('Confirm button shows progress and records only once', (
    tester,
  ) async {
    final repo = LongRosterFixture()..response = Completer<void>();
    final c = await openCheckIn(tester, repo);
    await c.submit('000123', fromQr: false);
    await tester.pumpAndSettle();
    final confirm = find.widgetWithText(FilledButton, 'Xác nhận check-in');
    await tester.tap(confirm);
    await tester.pump();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    expect(
      find.descendant(
        of: confirm,
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    await tester.tap(confirm, warnIfMissed: false);
    repo.response!.complete();
    await tester.pumpAndSettle();
    expect(repo.checkInCalls, 1);
    expect(find.text('Check-in thành công').hitTestable(), findsOneWidget);
  });

  testWidgets('A failed lookup keeps the field and the reason in view', (
    tester,
  ) async {
    await openCheckIn(tester, FakeRepository());
    await tapVisible(tester, 'Tra cứu');
    expect(find.text('Vui lòng nhập số BIB.').hitTestable(), findsOneWidget);
    expect(
      find.widgetWithText(TextField, 'Số BIB').hitTestable(),
      findsOneWidget,
    );
  });

  for (final (identity, status, button) in <(Json, String, String?)>[
    ({}, 'Thông tin khớp với ảnh CCCD', 'Xem ảnh CCCD'),
    (
      {
        'identityMismatches': ['fullName'],
      },
      'Họ tên khác với ảnh CCCD',
      'Xem ảnh CCCD',
    ),
    (
      {
        'identityMismatches': ['dateOfBirth', 'gender', 'idNumber'],
      },
      'Ngày sinh, giới tính, số CCCD khác với ảnh CCCD',
      'Xem ảnh CCCD',
    ),
    (
      {'identityQrRead': false, 'identityMismatches': null},
      'Hãy xem ảnh CCCD để đối chiếu',
      'Xem ảnh CCCD',
    ),
    (
      {'identityDocumentType': 'passport', 'identityQrRead': false},
      'Hãy xem ảnh hộ chiếu để đối chiếu',
      'Xem ảnh hộ chiếu',
    ),
    (
      {'isGuardianDocument': true, 'identityQrRead': false},
      'Ảnh là giấy tờ của người giám hộ, hãy đối chiếu với người đi cùng',
      'Xem ảnh CCCD',
    ),
    (
      {'hasIdentityPhoto': false},
      'Chưa có ảnh giấy tờ, hãy xem giấy tờ thật',
      null,
    ),
    (
      {'fromCache': true},
      'Đang mất mạng nên không xem được ảnh giấy tờ, hãy xem giấy tờ thật',
      null,
    ),
  ]) {
    testWidgets('Runner panel says «$status»', (tester) async {
      final repo = IdentityRepositoryFixture();
      repo.identity = {...repo.identity, ...identity};
      final c = await openCheckIn(tester, repo);
      await c.submit('000123', fromQr: false);
      await tester.pumpAndSettle();
      expect(find.text(status), findsOneWidget);
      expect(
        find.textContaining('Xem ảnh'),
        button == null ? findsNothing : findsOneWidget,
      );
      if (button != null) expect(find.text(button), findsOneWidget);
      expect(find.text('Ngày sinh: 12/08/1999 · Nữ'), findsOneWidget);
      expect(find.text('Xác nhận check-in'), findsOneWidget);
      expect(find.text('Huỷ'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Identity photo opens on request and is dropped when closed', (
    tester,
  ) async {
    final repo = IdentityRepositoryFixture();
    final c = await openCheckIn(tester, repo);
    await c.submit('000123', fromQr: false);
    await tester.pumpAndSettle();
    expect(repo.identityRequests, isEmpty);

    final cached = MemoryImage(repo.photo);
    await tapVisible(tester, 'Xem ảnh CCCD');
    expect(repo.identityRequests, ['r1']);
    expect(find.text('Ảnh CCCD của Nguyễn An'), findsOneWidget);
    expect(find.text('12/08/1999 · Nữ · 079123456789'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(imageCache.containsKey(cached), isTrue);

    await tester.tap(find.widgetWithText(TextButton, 'Đóng'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(imageCache.containsKey(cached), isFalse);
    expect(c.preview, isNotNull);
    expect(repo.checkInCalls, 0);

    await tapVisible(tester, 'Xem ảnh CCCD');
    expect(repo.identityRequests, ['r1', 'r1']);
    expect(tester.takeException(), isNull);
  });

  for (final failure in [
    AppException('Not found', 404),
    AppException(
      'Chỉ xem được ảnh giấy tờ trong giờ check-in.',
      400,
      'IDENTITY_PHOTO_CLOSED',
    ),
    NetworkException('Không tải được ảnh. Vui lòng kiểm tra kết nối mạng.'),
  ]) {
    testWidgets('Identity photo failure is explained: $failure', (
      tester,
    ) async {
      final repo = IdentityRepositoryFixture()..photoError = failure;
      final c = await openCheckIn(tester, repo);
      await c.submit('000123', fromQr: false);
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Xem ảnh CCCD');
      expect(
        find.text(
          failure.statusCode == 404
              ? 'Không có ảnh giấy tờ để xem. Hãy xem giấy tờ thật.'
              : failure.message,
        ),
        findsOneWidget,
      );
      expect(find.byType(Image), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, 'Đóng'));
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận check-in'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('An unclaimed ticket shows no identity status or confirm press', (
    tester,
  ) async {
    final repo = IdentityRepositoryFixture();
    repo.identity = {
      ...repo.identity,
      'requiresTicketClaim': true,
      'canConfirmPresence': false,
    };
    final c = await openCheckIn(tester, repo);
    await c.submit('000123', fromQr: false);
    await tester.pumpAndSettle();
    expect(
      find.text('VĐV cần nhận vé hợp lệ trước khi xác nhận có mặt.'),
      findsOneWidget,
    );
    expect(find.text('Thông tin khớp với ảnh CCCD'), findsNothing);
    expect(find.text('Xem ảnh CCCD'), findsNothing);
    expect(find.text('Xác nhận check-in'), findsNothing);
    expect(find.text('Huỷ'), findsNothing);
    expect(find.text('Đóng'), findsOneWidget);
  });

  testWidgets('Wrong-event QR can retry or focus manual lookup', (
    tester,
  ) async {
    await openCheckIn(tester, FakeRepository());
    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, '{"event_id":"event-2","bib":"000123"}');
    expect(
      find.text('QR không thuộc giải đang check-in.').hitTestable(),
      findsOneWidget,
    );
    await tapVisible(tester, 'Quét lại');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isFalse);

    await tapVisible(tester, 'Quét lại');
    expect(find.textContaining('cấp quyền camera'), findsOneWidget);
    await tapVisible(tester, 'Nhập BIB / CCCD');
    final bib = find.widgetWithText(TextField, 'Số BIB');
    expect(tester.widget<TextField>(bib).focusNode!.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    await tapVisible(tester, 'CCCD');
    expect(
      find.widgetWithText(TextField, 'Số CCCD của runner'),
      findsOneWidget,
    );
  });

  testWidgets('An offline QR stays pending and can be scanned again', (
    tester,
  ) async {
    final repo = OfflineRepositoryFixture();
    final c = await openCheckIn(tester, repo);
    await tapVisible(tester, 'Quét QR vé runner');
    await readQr(tester, '000123');
    await tapVisible(tester, 'Xác nhận check-in');
    expect(find.text('Đã lưu trên máy · Chờ đồng bộ'), findsOneWidget);
    expect(c.entries.single.checkedIn, isFalse);

    await tapVisible(tester, 'Quét vé tiếp theo');
    await readQr(tester, '000123');
    expect(find.text('Đã lưu trước đó · Chờ đồng bộ'), findsOneWidget);
    expect(find.text('Xác nhận check-in'), findsNothing);
    expect(find.text('Quét vé tiếp theo'), findsOneWidget);
    expect(c.pending.single.bib, '000123');
    expect(repo.checkInCalls, 1);
  });

  for (final width in [375.0, 768.0]) {
    testWidgets(
      'Group sheet at width $width cannot open member check-in; manual lookup still works',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final repo = GroupRepositoryFixture();
        final c = CheckInController(repo);
        await c.refresh();
        await c.select(c.assignments.first);
        await c.submit('000123', fromQr: false);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(body: CheckInScreen(controller: c)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Người khác nhận hộ'), findsNothing);
        expect(find.text('Họ tên người nhận hộ'), findsNothing);
        expect(find.text('Vé nhóm · Chính chủ'), findsWidgets);
        final viewGroup = find.text('Xem thành viên').first;
        await tester.ensureVisible(viewGroup);
        await tester.pumpAndSettle();
        await tester.tap(viewGroup);
        await tester.pumpAndSettle();
        expect(find.text('Thành viên trong nhóm'), findsOneWidget);
        expect(find.text('Chờ duyệt hồ sơ'), findsOneWidget);
        expect(find.byKey(const Key('group-check-in-r3')), findsNothing);
        expect(find.byKey(const Key('group-check-in-r2')), findsNothing);
        expect(find.text('Kiểm tra người này'), findsNothing);
        expect(find.text('Xác nhận check-in').hitTestable(), findsNothing);
        expect(c.preview!.registrationId, 'r1');
        expect(repo.checkInCalls, 0);
        await tester.tap(find.byTooltip('Đóng danh sách nhóm'));
        await tester.pumpAndSettle();
        await tapVisible(tester, 'Huỷ');
        final bib = find.widgetWithText(TextField, 'Số BIB');
        await tester.ensureVisible(bib);
        await tester.enterText(bib, '000124');
        await tapVisible(tester, 'Tra cứu');
        await tester.pumpAndSettle();
        expect(c.preview!.registrationId, 'r2');
        expect(
          tester
              .widget<TextField>(find.widgetWithText(TextField, 'Số BIB'))
              .controller!
              .text,
          '000124',
        );
        expect(repo.checkInCalls, 0);
        final verify = find.text('Xác nhận check-in');
        await tester.ensureVisible(verify);
        await tester.pumpAndSettle();
        await tester.tap(verify);
        await tester.pumpAndSettle();
        expect(c.groupMembers.first.checkedIn, isFalse);
        expect(c.groupMembers[1].checkedIn, isTrue);
        expect(repo.checkInCalls, 1);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        c.dispose();
      },
    );
  }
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
            tracking: dutyTrackingFixture(),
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
      expect(find.byTooltip('Mở menu RaceDay'), findsNothing);
      expect(find.byTooltip('Thông tin nhân sự'), findsOneWidget);
      expect(find.byTooltip('Đăng xuất'), findsOneWidget);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold).first).drawer,
        isNull,
      );

      await tester.tap(find.text('Vào check-in').first);
      await tester.pumpAndSettle();
      expect(find.text('Quét QR vé runner'), findsOneWidget);
      expect(repository.loadedEventIds, ['event-1']);
      await tester.tap(find.byTooltip('Mở menu RaceDay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chọn giải khác'));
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
      expect(find.text('Đổi giải'), findsNothing);
      expect(find.text('RaceDay Trail'), findsNothing);
      await tester.tap(find.text('Chọn giải khác'));
      await tester.pumpAndSettle();
      final nextEvent = find.text('Vào check-in').last;
      await tester.ensureVisible(nextEvent);
      await tester.pumpAndSettle();
      await tester.tap(nextEvent);
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Trail'), findsOneWidget);
      expect(find.text('RaceDay Marathon'), findsNothing);

      await tester.tap(find.byTooltip('Làm mới'));
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Trail'), findsOneWidget);
    },
  );

  testWidgets(
    'Staff can open their profile before and after selecting an event',
    (tester) async {
      tester.view.physicalSize = const Size(350, 680);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeRepository();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: StaffScreen(
            tracking: dutyTrackingFixture(),
            user: const UserEntity(
              username: 'demo.staff',
              fullName: 'Nguyễn An',
              email: 'staff@example.test',
              role: 'Race-staff',
              token: 'demo-token',
            ),
            repository: repository,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Thông tin nhân sự'));
      await tester.pumpAndSettle();

      Future<void> openProfileInEvent() async {
        await tester.tap(find.byTooltip('Mở menu RaceDay'));
        await tester.pumpAndSettle();
        await tapVisible(tester, 'Thông tin nhân sự');
      }

      expect(find.text('Nguyễn An'), findsOneWidget);
      expect(find.text('demo.staff'), findsOneWidget);
      expect(find.text('staff@example.test'), findsOneWidget);
      expect(find.text('Nhân sự giải chạy'), findsOneWidget);
      expect(find.text('Chưa chọn giải'), findsOneWidget);
      expect(find.text('demo-token'), findsNothing);
      expect(repository.loadedEventIds, isEmpty);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Vào check-in');
      await openProfileInEvent();
      await tester.ensureVisible(find.text('Quầy 1'));
      await tester.pumpAndSettle();
      expect(find.text('RaceDay Marathon'), findsOneWidget);
      expect(find.text('Quầy 1'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Quét QR vé runner'), findsOneWidget);
      expect(repository.loadedEventIds, ['event-1']);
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
          tracking: dutyTrackingFixture(),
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
    await tester.tap(find.byTooltip('Mở menu RaceDay'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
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
            tracking: dutyTrackingFixture(),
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
          home: Scaffold(
            body: CheckInScreen(
              controller: controller,
              imagePicker: KitCameraFixture(),
            ),
          ),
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
      expect(find.text('BIB 000123 · Nguyễn An'), findsOneWidget);
      expect(repository.checkInCalls, 0);
      expect(repository.kitConfirmCalls, 0);
      expect(find.text('Xem ảnh xác nhận'), findsNothing);
      expect(find.text('Xác nhận đã nhận kit'), findsNothing);
      expect(controller.entries.single.checkedIn, false);
      await tester.ensureVisible(find.text('Xác nhận check-in'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận check-in'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check-in thành công'), findsOneWidget);
      expect(repository.checkInCalls, 1);
      expect(controller.entries.single.checkedIn, true);
      expect(controller.entries.single.kitCollected, false);
      expect(find.textContaining('BIB 000123 · Nguyễn An'), findsOneWidget);
      final confirmKit = find.text('Xác nhận đã nhận kit').first;
      expect(confirmKit.hitTestable(), findsOneWidget);
      await tester.tap(confirmKit);
      await tester.pumpAndSettle();
      await tapVisible(tester, 'Chụp ảnh');
      final sendKit = find.widgetWithText(FilledButton, 'Xác nhận phát kit');
      await tester.ensureVisible(sendKit);
      await tester.tap(sendKit);
      await tester.pumpAndSettle();
      expect(repository.kitConfirmCalls, 1);
      expect(repository.kitPhoto, isNotEmpty);
      expect(controller.entries.single.kitCollected, true);
      expect(controller.lastResult!.kitCollected, true);
      expect(find.text('Xác nhận đã nhận kit'), findsNothing);
      await tapVisible(tester, 'Xem ảnh xác nhận');
      expect(repository.photoRequests, ['r1']);
      expect(find.text('Ảnh xác nhận trao kit'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Đóng').last);
      await tester.pumpAndSettle();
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
      expect(find.text('Xác nhận check-in'), findsNothing);
      expect(repository.checkInCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    },
  );
  for (final failure in [
    null,
    AppException('Not found', 404),
    NetworkException('Không tải được ảnh. Vui lòng kiểm tra kết nối mạng.'),
  ]) {
    testWidgets('Previously collected kit photo opens with $failure', (
      tester,
    ) async {
      final repo = CollectedKitFixture()..kitPhotoError = failure;
      final photo = await KitCameraFixture().pickImage(
        source: ImageSource.camera,
      );
      repo.kitPhoto = await photo!.readAsBytes();
      final controller = await openCheckIn(tester, repo);
      await tester.scrollUntilVisible(
        find.text('Xem ảnh xác nhận'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(tester, 'Xem ảnh xác nhận');
      expect(repo.photoRequests, ['r1']);
      if (failure == null) {
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
      } else {
        expect(
          find.text(
            failure.statusCode == 404
                ? 'Ảnh xác nhận không có hoặc đã hết thời gian lưu trữ.'
                : failure.message,
          ),
          findsOneWidget,
        );
        expect(find.byType(Image), findsNothing);
      }
      await tester.tap(find.widgetWithText(TextButton, 'Đóng'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(controller.entries.single.kitCollected, isTrue);
      expect(repo.kitConfirmCalls, 0);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Kit pickup after check-in on a narrow phone has no proxy or outside-window option',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 800);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repo = ClaimRepositoryFixture()..duplicate = true;
      final c = CheckInController(repo);
      await c.refresh();
      await c.select(c.assignments.first);
      await c.submit('000123', fromQr: false);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CheckInScreen(controller: c, imagePicker: KitCameraFixture()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận VĐV có mặt'), findsNothing);
      final button = find.text('Xác nhận đã nhận kit').first;
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Người khác nhận kit hộ'), findsNothing);
      expect(find.text('Họ tên người nhận hộ'), findsNothing);
      expect(find.text('CCCD / hộ chiếu người nhận hộ'), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
      expect(find.text('Lý do phát ngoài giờ (nếu có)'), findsNothing);
      expect(
        find.text(
          'Chỉ xác nhận khi đã trao kit trực tiếp cho VĐV. Check-in có mặt là thao tác riêng.',
        ),
        findsOneWidget,
      );
      final confirm = find.widgetWithText(FilledButton, 'Xác nhận phát kit');
      expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
      await tapVisible(tester, 'Chụp ảnh');
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(repo.handover?.containsKey('outsideWindowReason'), isFalse);
      expect(repo.kitConfirmCalls, 1);
      expect(repo.kitPhoto, isNotEmpty);
      expect(repo.checkInCalls, 0);
      expect(c.preview!.checkedIn, isTrue);
      expect(c.preview!.kitCollected, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}
