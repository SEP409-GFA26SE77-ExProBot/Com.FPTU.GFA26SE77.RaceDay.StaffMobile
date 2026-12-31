import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_mobile/core/errors/app_exceptions.dart';
import 'package:staff_mobile/core/network/api_client.dart';
import 'package:staff_mobile/features/authentication/data/datasources/auth_local_data_source.dart';
import 'package:staff_mobile/features/authentication/data/datasources/auth_remote_data_source.dart';
import 'package:staff_mobile/features/authentication/data/models/user_model.dart';
import 'package:staff_mobile/features/check_in/data/datasources/check_in_local_data_source.dart';
import 'package:staff_mobile/features/check_in/data/datasources/check_in_remote_data_source.dart';
import 'package:staff_mobile/features/check_in/data/repositories/check_in_repository_impl.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_input.dart';
import 'package:staff_mobile/features/check_in/domain/check_in_models.dart';
import 'package:staff_mobile/features/check_in/presentation/controller/check_in_controller.dart';

const eventId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
final assignment = {
  'eventId': eventId,
  'eventName': 'RaceDay Marathon',
  'role': 'race-staff',
  'status': 'active',
  'stationLabel': 'Quầy check-in',
  'eventDate': DateTime.now()
      .add(const Duration(days: 2))
      .toIso8601String()
      .split('T')
      .first,
};
const runner = {
  'registrationId': 'registration-1',
  'bibNumber': '000123',
  'fullName': 'Nguyễn An',
  'status': 'confirmed',
  'checkedIn': false,
  'checkedInAtUtc': null,
  'distanceLabel': 'Road · 10 KM',
  'distanceKm': 10,
};
const qr =
    '{"user_id":"runner-1","bib":"000123","event_id":"$eventId","distance":"10 KM"}';
final serverResult = {
  ...runner,
  'eventId': eventId,
  'checkedInAtUtc': '2026-10-22T02:30:00Z',
  'alreadyCheckedIn': false,
};

String jwt({int? expiry, String role = 'Race-staff'}) {
  final body = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': 'volunteer-1',
        'preferred_username': 'vol1',
        'http://schemas.microsoft.com/ws/2008/06/identity/claims/role': role,
        'exp':
            expiry ??
            DateTime.now()
                    .add(const Duration(hours: 1))
                    .millisecondsSinceEpoch ~/
                1000,
      }),
    ),
  );
  return 'e30.$body.signature';
}

http.Response response(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late AuthLocalDataSourceImpl session;
  late CheckInLocalDataSource local;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    session = AuthLocalDataSourceImpl();
    await session.saveUser(
      UserModel(
        id: 'volunteer-1',
        username: 'vol1',
        role: 'Race-staff',
        token: jwt(),
      ),
    );
    local = CheckInLocalDataSource(prefs, 'volunteer-1');
    ApiClient.onSessionExpired = null;
  });
  tearDown(() => ApiClient.onSessionExpired = null);

  CheckInRepositoryImpl repository(
    FutureOr<http.Response> Function(http.Request) handler,
  ) => CheckInRepositoryImpl(
    local: local,
    remote: CheckInRemoteDataSource(
      session: session,
      client: ApiClient(
        client: MockClient((request) async => handler(request)),
      ),
    ),
  );

  test('Kit photo fetch uses the authenticated binary endpoint', () async {
    final token = (await session.getSavedUser())!.token;
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAEElEQVR4nGP8zwACTGCSAQANHQEDgslx/wAAAABJRU5ErkJggg==',
    );
    final repo = repository((request) {
      expect(request.method, 'GET');
      expect(
        request.url.path,
        '/api/v1/event/registrations/registration-1/kit/photo',
      );
      expect(request.headers['Authorization'], 'Bearer $token');
      return http.Response.bytes(
        bytes,
        200,
        headers: {'content-type': 'image/png'},
      );
    });
    expect(await repo.kitPhotoBytes('registration-1'), bytes);
  });

  test('Identity photo has its own endpoint and stays off the device', () async {
    final token = (await session.getSavedUser())!.token;
    final before = {for (final key in prefs.getKeys()) key: prefs.get(key)};
    final bytes = Uint8List.fromList([255, 216, 255, 224, 1, 2, 3]);
    final repo = repository((request) {
      expect(request.method, 'GET');
      expect(
        request.url.path,
        '/api/v1/event/registrations/registration-1/identity-photo',
      );
      expect(request.headers['Authorization'], 'Bearer $token');
      return http.Response.bytes(
        bytes,
        200,
        headers: {'content-type': 'image/jpeg'},
      );
    });
    expect(await repo.identityPhotoBytes('registration-1'), bytes);
    expect({for (final key in prefs.getKeys()) key: prefs.get(key)}, before);
  });

  test('Identity photo refusal keeps the server message', () async {
    final repo = repository(
      (_) => response({
        'error': 'Ngoài giờ check-in nên không xem được ảnh giấy tờ.',
        'code': 'IDENTITY_PHOTO_CLOSED',
      }, 400),
    );
    await expectLater(
      repo.identityPhotoBytes('registration-1'),
      throwsA(
        isA<AppException>()
            .having((e) => e.code, 'code', 'IDENTITY_PHOTO_CLOSED')
            .having(
              (e) => e.message,
              'message',
              'Ngoài giờ check-in nên không xem được ảnh giấy tờ.',
            ),
      ),
    );
  });

  test('Kit photo fetch preserves not found and session expiration', () async {
    var expired = 0;
    ApiClient.onSessionExpired = () => expired++;
    for (final status in [404, 401]) {
      final repo = repository((_) => response({}, status));
      await expectLater(
        repo.kitPhotoBytes('registration-1'),
        throwsA(
          isA<AppException>().having((e) => e.statusCode, 'status', status),
        ),
      );
    }
    expect(expired, 1);
  });

  test(
    'Kit photo fetch rejects a non-image response and network failure',
    () async {
      await expectLater(
        repository(
          (_) => response({'error': 'not an image'}),
        ).kitPhotoBytes('registration-1'),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repository(
          (_) => throw http.ClientException('offline'),
        ).kitPhotoBytes('registration-1'),
        throwsA(isA<NetworkException>()),
      );
    },
  );

  test(
    'Kit support wire uses authenticated multipart and separate photo URL',
    () async {
      final token = (await session.getSavedUser())!.token;
      final repo = repository((request) {
        expect(request.headers['Authorization'], 'Bearer $token');
        if (request.url.path.endsWith('/resolve')) {
          expect(request.method, 'POST');
          expect(request.url.queryParameters['eventId'], eventId);
          expect(request.body, contains('name="outcome"'));
          expect(request.body, contains('supplemented'));
          expect(request.body, contains('name="file"'));
          return response({'status': 'resolved'});
        }
        expect(request.method, 'GET');
        expect(
          request.url.path,
          '/api/v1/event/registrations/registration-1/kit-support/photo',
        );
        return http.Response.bytes(
          [137, 80, 78, 71],
          200,
          headers: {'content-type': 'image/png'},
        );
      });
      final result = await repo.remote.resolveKitSupport(
        eventId,
        'registration-1',
        'supplemented',
        'Đã trao áo',
        photo: Uint8List.fromList([1, 2, 3]),
      );
      expect(result['status'], 'resolved');
      expect(await repo.remote.kitResolutionPhoto('registration-1'), [
        137,
        80,
        78,
        71,
      ]);
    },
  );

  Future<void> seed() async {
    await local.write('assignments', [assignment]);
    await local.write('list_$eventId', [runner]);
  }

  test(
    'Group lookup, check-in and kit confirmation update only the selected member',
    () async {
      final members = [
        {...runner, 'groupId': 'group-1', 'isProxy': false},
        {
          ...runner,
          'registrationId': 'registration-2',
          'bibNumber': '000124',
          'fullName': 'Nguyễn Bình',
          'groupId': 'group-1',
          'isProxy': true,
        },
        {
          ...runner,
          'registrationId': 'registration-3',
          'bibNumber': '',
          'fullName': 'Chờ duyệt',
          'status': 'pending_approval',
          'groupId': 'group-1',
          'isProxy': true,
        },
      ];
      final requests = <http.Request>[];
      final repo = repository((r) {
        requests.add(r);
        if (r.url.path.endsWith('/staff/me')) return response([assignment]);
        if (r.url.path.endsWith('/check-ins')) {
          expect(r.url.queryParameters['eventId'], eventId);
          return response(
            r.url.queryParameters['groupId'] == 'group-1'
                ? members
                : members.take(2).toList(),
          );
        }
        if (r.url.path.endsWith('/kit')) {
          return response({'kitCollectedAtUtc': '2026-12-13T10:00:00Z'});
        }
        final body = jsonDecode(r.body) as Map;
        expect(body.containsKey('proxyName'), isFalse);
        expect(body.containsKey('proxyIdNumber'), isFalse);
        final member = members.firstWhere((m) => m['bibNumber'] == body['bib']);
        if (r.url.path.endsWith('/preview')) {
          return response({...member, 'eventId': eventId});
        }
        member['checkedIn'] = true;
        member['checkedInAtUtc'] = '2026-12-13T09:59:00Z';
        return response({...member, 'eventId': eventId});
      });
      final c = CheckInController(repo);
      await c.refresh();
      await c.select(c.assignments.first);
      await c.submit('000124', fromQr: false);
      expect(c.preview!.isProxy, isTrue);
      expect(c.groupMembers, hasLength(3));
      expect(c.groupMembers.last.status, 'pending_approval');
      expect(requests.where((r) => r.url.path.endsWith('/check-in')), isEmpty);
      await c.verify();
      expect(c.groupMembers[0].checkedIn, isFalse);
      expect(c.groupMembers[1].checkedIn, isTrue);
      expect(await c.confirmKit('registration-2'), isTrue);
      expect(c.groupMembers[0].kitCollected, isFalse);
      expect(c.groupMembers[1].kitCollected, isTrue);
      expect(requests.last.url.path, endsWith('/registration-2/kit'));
      final offlineRepo = repository((_) => throw NetworkException());
      final cached = await offlineRepo.groupMembers(eventId, 'group-1');
      expect(cached.offline, isTrue);
      expect(cached.value[1].checkedIn, isTrue);
      expect(cached.value[1].kitCollected, isTrue);
      expect(cached.value[0].kitCollected, isFalse);
      c.clearSelection();
      expect(c.groupId, isNull);
      expect(c.groupMembers, isEmpty);
      c.dispose();
    },
  );

  test(
    'Current and cached legacy assignment roles use the Race-staff label',
    () {
      for (final role in [
        'race-staff',
        'RaceStaff',
        'race_staff',
        ' Coordinator ',
        'volunteer',
      ]) {
        final item = StaffAssignment({...assignment, 'role': role});
        expect(item.role, 'race-staff');
        expect(item.roleLabel, 'Nhân sự giải chạy');
      }
      expect(
        StaffAssignment({...assignment, 'role': 'Photographer'}).roleLabel,
        'Nhiếp ảnh gia',
      );
      for (final role in [null, '', 'new-role']) {
        expect(
          StaffAssignment({...assignment, 'role': role}).roleLabel,
          'Chưa xác định vai trò',
        );
      }
    },
  );

  test(
    'All IAM roles can log in; event access still comes from assignments',
    () async {
      for (final role in [
        'User',
        'Admin',
        'Organizer',
        'Race-staff',
        'Photographer',
        'Manager',
      ]) {
        final remote = AuthRemoteDataSourceImpl(
          client: ApiClient(
            client: MockClient(
              (_) async => response({'accessToken': jwt(role: role)}),
            ),
          ),
        );
        await session.saveUser(await remote.login('vol1', 'password123'));
        expect((await session.getSavedUser())!.role, role);
        final repo = repository((_) => response([]));
        expect((await repo.assignments()).value, isEmpty);
      }
      expect(UserModel.fromToken(token: '', payload: {}).role, 'Unknown');
      expect(
        UserModel.fromToken(
          token: '',
          payload: {'roleId': '22222222-anything'},
        ).role,
        'Unknown',
      );
    },
  );

  test(
    'Legacy cached assignments and pending check-ins survive the role rename',
    () async {
      await local.write('assignments', [
        {...assignment, 'role': 'volunteer'},
      ]);
      await local.write('list_$eventId', [runner]);
      final offline = repository((_) => throw http.ClientException('offline'));
      final cached = (await offline.assignments()).value.single;
      expect(cached.roleLabel, 'Nhân sự giải chạy');
      await offline.checkIn(CheckInInput.qr(eventId, qr));
      final online = repository(
        (request) => response(
          request.url.path.endsWith('/staff/me') ? [assignment] : serverResult,
        ),
      );
      await online.assignments();
      expect((await online.pending()).length, 1);
      await online.synchronize({eventId});
      expect(await online.pending(), isEmpty);
    },
  );

  test(
    'An active Photographer assignment can load the roster and check in',
    () async {
      await session.saveUser(
        UserModel(
          username: 'photo',
          role: 'Photographer',
          token: jwt(role: 'Photographer'),
        ),
      );
      final repo = repository(
        (request) => response(switch (request.url.path) {
          '/api/v1/event/staff/me' => [
            {...assignment, 'role': 'photographer'},
          ],
          '/api/v1/event/check-ins' => [runner],
          _ => serverResult,
        }),
      );
      expect((await repo.assignments()).value.single.role, 'photographer');
      expect((await repo.entries(eventId)).value.single.bibNumber, '000123');
      expect(
        (await repo.checkIn(CheckInInput.qr(eventId, qr))).pendingSync,
        isFalse,
      );
    },
  );

  test(
    'Race-staff login uses IAM payload and restores a valid session',
    () async {
      final remote = AuthRemoteDataSourceImpl(
        client: ApiClient(
          client: MockClient((request) async {
            expect(request.url.path, '/api/v1/iam/auth/login');
            expect(jsonDecode(request.body), {
              'username': 'vol1',
              'password': 'password123',
            });
            return response({'accessToken': jwt()});
          }),
        ),
      );
      final user = await remote.login(' vol1 ', 'password123');
      expect(user.role, 'Race-staff');
      expect(user.username, 'vol1');
      await session.saveUser(user);
      expect((await session.getSavedUser())!.id, 'volunteer-1');
    },
  );

  test(
    'Expired session is cleared and never makes an authenticated call',
    () async {
      await session.saveUser(
        UserModel(username: 'vol1', role: 'Race-staff', token: jwt(expiry: 1)),
      );
      var calls = 0;
      var expired = 0;
      ApiClient.onSessionExpired = () => expired++;
      final repo = repository((_) {
        calls++;
        return response([]);
      });
      await expectLater(repo.assignments(), throwsA(isA<AuthException>()));
      expect(calls, 0);
      expect(expired, 1);
      expect(await session.getSavedUser(), isNull);
    },
  );

  test(
    'Assigned events, roster and QR POST match UserWeb and backend contracts',
    () async {
      final requests = <http.Request>[];
      final repo = repository((request) {
        requests.add(request);
        expect(request.headers['Authorization'], startsWith('Bearer '));
        switch (request.url.path) {
          case '/api/v1/event/staff/me':
            return response([
              assignment,
              {...assignment, 'eventId': 'inactive', 'status': 'invited'},
            ]);
          case '/api/v1/event/check-ins':
            expect(request.url.queryParameters, {'eventId': eventId});
            return response([runner]);
          case '/api/v1/event/check-in':
            expect(request.method, 'POST');
            expect(jsonDecode(request.body), {
              'eventId': eventId,
              'qrPayload': qr,
            });
            return response(serverResult);
          default:
            fail('Unexpected endpoint: ${request.url}');
        }
      });
      final assigned = (await repo.assignments()).value.single;
      expect(assigned.eventId, eventId);
      expect(assigned.roleLabel, 'Nhân sự giải chạy');
      expect((await repo.entries(eventId)).value.single.bibNumber, '000123');
      final result = await repo.checkIn(CheckInInput.qr(eventId, qr));
      expect(result.fullName, 'Nguyễn An');
      expect(result.pendingSync, false);
      expect(local.read('list_$eventId')!.single['checkedIn'], true);
      expect(requests.length, 3);
    },
  );

  test('Manual and numeric QR preserve BIB leading zeroes', () {
    expect(CheckInInput.manual(eventId, ' 000123 ').toJson(), {
      'eventId': eventId,
      'bib': '000123',
    });
    expect(CheckInInput.qr(eventId, '000123').toJson(), {
      'eventId': eventId,
      'bib': '000123',
    });
  });

  test('CCCD input strips spaces/dots and is never queued offline', () async {
    expect(CheckInInput.idNumber(eventId, ' 079 123.456-789 ').toJson(), {
      'eventId': eventId,
      'idNumber': '079123456789',
    });
    expect(
      () => CheckInInput.idNumber(eventId, '12 3'),
      throwsA(isA<AppException>()),
    );
    await local.write('assignments', [assignment]);
    await local.write('list_$eventId', [runner]);
    final offline = repository((_) => throw http.ClientException('offline'));
    await expectLater(
      offline.checkIn(CheckInInput.idNumber(eventId, '079123456789')),
      throwsA(isA<AppException>()),
    );
    expect(await offline.pending(), isEmpty);
  });

  test(
    'Wrong-event, payment, malformed and empty QR are rejected before POST',
    () {
      for (final raw in [
        qr.replaceAll(eventId, 'another-event'),
        '[object Object]',
        '[]',
        'https://payment.example/123',
        '{"amount":100}',
        '',
        '{"bib":123}',
      ]) {
        expect(
          () => CheckInInput.qr(eventId, raw),
          throwsA(isA<AppException>()),
        );
      }
      expect(
        () => CheckInInput.manual(eventId, ' '),
        throwsA(isA<AppException>()),
      );
    },
  );

  test(
    'Outside-window offline scan is rejected once and retains its original capture time',
    () async {
      await seed();
      await repository(
        (_) => throw http.ClientException('offline'),
      ).checkIn(CheckInInput.qr(eventId, qr));
      final capturedAt = local.pending.single.request['capturedAtUtc'];
      final bodies = <Map<String, dynamic>>[];
      final repo = repository((request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        bodies.add(body);
        return response({
          'error': 'Ngoài giờ nhận kit',
          'code': 'KIT_OUTSIDE_WINDOW',
        }, 400);
      });
      expect(await repo.synchronize({eventId}), true);
      expect(bodies.length, 1);
      expect(bodies.single.containsKey('outsideWindowReason'), isFalse);
      expect(bodies.single['capturedAtUtc'], capturedAt);
      expect((await repo.pending()).single.error, 'Ngoài giờ nhận kit');
      expect(local.read('list_$eventId')!.single['checkedIn'], isFalse);
    },
  );

  test(
    'Check-in input carries presence without any outside-window override',
    () {
      final input = CheckInInput.manual(eventId, '000123').withPresence(true);
      expect(input.toJson(), {
        'eventId': eventId,
        'bib': '000123',
        'confirmPresence': true,
      });
    },
  );

  test('Server duplicate result retains first check-in timestamp', () async {
    final repo = repository(
      (_) => response({...serverResult, 'alreadyCheckedIn': true}),
    );
    final result = await repo.checkIn(CheckInInput.qr(eventId, qr));
    expect(result.alreadyCheckedIn, true);
    expect(result.checkedInAt, DateTime.parse('2026-10-22T02:30:00Z'));
  });

  testWidgets('A slow check-in is queued offline after eight seconds', (
    tester,
  ) async {
    await seed();
    final reply = Completer<http.Response>();
    final repo = repository((_) => reply.future);
    CheckInResult? result;
    unawaited(
      repo
          .checkIn(CheckInInput.qr(eventId, qr))
          .then((value) => result = value),
    );

    await tester.pump();
    await tester.pump(const Duration(seconds: 7));
    expect(result, isNull);
    await tester.pump(const Duration(seconds: 1));
    final resultAtDeadline = result;

    reply.complete(response(serverResult));
    await tester.pump();

    expect(resultAtDeadline?.pendingSync, isTrue);
    expect((await repo.pending()).single.bib, '000123');
  });

  test(
    'Offline queue is durable, deduplicated and isolated by staff account',
    () async {
      await seed();
      final repo = repository((_) => throw http.ClientException('offline'));
      expect((await repo.assignments()).offline, true);
      expect((await repo.entries(eventId)).offline, true);
      final first = await repo.checkIn(CheckInInput.qr(eventId, qr));
      final second = await repo.checkIn(CheckInInput.qr(eventId, qr));
      expect(first.pendingSync, true);
      expect(first.checkedIn, false);
      expect(second.alreadyCheckedIn, true);
      expect((await repo.pending()).length, 1);
      expect(local.read('list_$eventId')!.single['checkedIn'], false);
      expect(CheckInLocalDataSource(prefs, 'volunteer-1').pending.length, 1);
      expect(CheckInLocalDataSource(prefs, 'volunteer-2').pending, isEmpty);
    },
  );

  test(
    'Offline unknown runner / missing cache / user-only QR cannot be checked in',
    () async {
      final repo = repository((_) => throw http.ClientException('offline'));
      await expectLater(
        repo.checkIn(CheckInInput.qr(eventId, qr)),
        throwsA(isA<AppException>()),
      );
      await seed();
      await expectLater(
        repo.checkIn(CheckInInput.manual(eventId, '999')),
        throwsA(isA<AppException>()),
      );
      await expectLater(
        repo.checkIn(CheckInInput.qr(eventId, '{"user_id":"runner-1"}')),
        throwsA(isA<AppException>()),
      );
      expect(await repo.pending(), isEmpty);
    },
  );

  test(
    'HTTP errors and malformed success responses never become offline success',
    () async {
      await seed();
      for (final code in [400, 401, 403, 500]) {
        final repo = repository((_) => response({'message': 'Denied'}, code));
        await expectLater(
          repo.checkIn(CheckInInput.qr(eventId, qr)),
          throwsA(isA<AppException>()),
        );
        expect(await repo.pending(), isEmpty);
      }
      final invalid = repository((_) => http.Response('not-json', 200));
      await expectLater(
        invalid.checkIn(CheckInInput.qr(eventId, qr)),
        throwsA(isA<AppException>()),
      );
      expect(await invalid.pending(), isEmpty);
    },
  );

  test(
    'Sync resends original QR and clears only server-acknowledged entries',
    () async {
      await seed();
      await repository(
        (_) => throw http.ClientException('offline'),
      ).checkIn(CheckInInput.qr(eventId, qr));
      final denied = repository((request) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        // The real scan time travels with the replay so the server can judge the kit window.
        expect(body.remove('capturedAtUtc'), isA<String>());
        expect(body, {'eventId': eventId, 'qrPayload': qr});
        return response({'message': 'Runner no longer confirmed'}, 400);
      });
      expect(await denied.synchronize({eventId}), true);
      expect(
        (await denied.pending()).single.error,
        'Runner no longer confirmed',
      );
      final restored = repository(
        (_) => response({...serverResult, 'alreadyCheckedIn': true}),
      );
      await restored.synchronize({eventId});
      expect(await restored.pending(), isEmpty);
      expect(
        local.read('list_$eventId')!.single['checkedInAtUtc'],
        '2026-10-22T02:30:00Z',
      );
    },
  );

  test(
    'Revoked assignments and network failures keep queue without false confirmation',
    () async {
      await seed();
      final offline = repository((_) => throw http.ClientException('offline'));
      await offline.checkIn(CheckInInput.qr(eventId, qr));
      expect(await offline.synchronize({eventId}), false);
      expect((await offline.pending()).length, 1);
      var calls = 0;
      final repo = repository((_) {
        calls++;
        return response(serverResult);
      });
      await repo.synchronize({});
      expect(calls, 0);
      expect((await repo.pending()).single.error, contains('Active'));
    },
  );

  test(
    'QR preview only commits after verification and never persists CCCD',
    () async {
      final commits = <Json>[];
      final repo = repository((request) {
        if (request.url.path.endsWith('/staff/me')) {
          return response([assignment]);
        }
        if (request.url.path.endsWith('/check-ins')) return response([runner]);
        if (request.url.path.endsWith('/preview')) {
          expect(jsonDecode(request.body)['qrPayload'], qr);
          return response({
            ...runner,
            'eventId': eventId,
            'idNumber': '079123456789',
          });
        }
        commits.add(Json.from(jsonDecode(request.body) as Map));
        return response(serverResult);
      });
      final controller = CheckInController(repo);
      await controller.refresh();
      expect(await controller.verify(), isNull);
      await controller.select(controller.assignments.single);
      await controller.submit(qr, fromQr: true);
      expect(controller.preview!.idNumber, '079123456789');
      expect(commits, isEmpty);
      expect(controller.entries.single.checkedIn, false);
      expect(await repo.pending(), isEmpty);
      expect(
        prefs.getKeys().any(
          (key) => prefs.get(key).toString().contains('079123456789'),
        ),
        false,
      );
      controller.cancelPreview();
      expect(await controller.verify(), isNull);
      expect(commits, isEmpty);
      await controller.submit(qr, fromQr: true);
      await controller.verify();
      expect(commits.single['qrPayload'], qr);
      expect(controller.preview, isNull);
      expect(controller.entries.single.checkedIn, true);
      controller.dispose();
    },
  );

  test('Scanning a signed QR records nothing until staff confirms', () async {
    final commits = <Json>[];
    var closed = true;
    final repo = repository((request) {
      if (request.url.path.endsWith('/staff/me')) return response([assignment]);
      if (request.url.path.endsWith('/check-ins')) return response([runner]);
      if (request.url.path.endsWith('/preview')) {
        return response({
          ...runner,
          'eventId': eventId,
          'idNumber': '079123456789',
        });
      }
      commits.add(Json.from(jsonDecode(request.body) as Map));
      return closed
          ? response({
              'error': 'Ngoài giờ check-in',
              'code': 'KIT_OUTSIDE_WINDOW',
            }, 400)
          : response(serverResult);
    });
    final controller = CheckInController(repo);
    await controller.refresh();
    await controller.select(controller.assignments.single);

    await controller.submit(qr, fromQr: true);
    expect(controller.preview, isNotNull);
    expect(controller.lastResult, isNull);
    expect(commits, isEmpty);

    await controller.verify();
    expect(commits, hasLength(1));
    expect(controller.error, 'Ngoài giờ check-in');
    expect(controller.preview, isNotNull);
    expect(controller.entries.single.checkedIn, isFalse);

    closed = false;
    await controller.verify();
    expect(commits, hasLength(2));
    expect(commits.last['qrPayload'], qr);
    expect(await controller.verify(), isNull);
    expect(commits, hasLength(2));
    expect(controller.preview, isNull);
    expect(controller.entries.single.checkedIn, isTrue);
    expect(controller.lastResult!.data['idNumber'], '079123456789');
    expect(
      prefs.getKeys().any(
        (key) => prefs.get(key).toString().contains('079123456789'),
      ),
      isFalse,
    );
    controller.dispose();
  });

  test('Offline preview does not queue until staff verifies', () async {
    await seed();
    final repo = repository((_) => throw http.ClientException('offline'));
    final controller = CheckInController(repo);
    await controller.refresh();
    await controller.select(controller.assignments.single);
    await controller.submit(qr, fromQr: true);
    expect(controller.preview!.fromCache, true);
    expect(controller.preview!.idNumber, isNull);
    expect(await repo.pending(), isEmpty);
    controller.cancelPreview();
    expect(await repo.pending(), isEmpty);
    await controller.submit(qr, fromQr: true);
    await controller.verify();
    expect((await repo.pending()).length, 1);
    expect(controller.entries.single.checkedIn, false);
    expect(controller.lastResult!.pendingSync, true);
    controller.dispose();
  });

  test(
    'Outside-window confirmation preserves preview and reports a blocking error without retrying',
    () async {
      var commits = 0;
      final repo = repository((request) {
        if (request.url.path.endsWith('/staff/me')) {
          return response([assignment]);
        }
        if (request.url.path.endsWith('/check-ins')) return response([runner]);
        if (request.url.path.endsWith('/preview')) {
          return response({...runner, 'eventId': eventId});
        }
        commits++;
        final body = jsonDecode(request.body) as Json;
        expect(body.containsKey('outsideWindowReason'), isFalse);
        return response({
          'error': 'Ngoài giờ nhận kit',
          'code': 'KIT_OUTSIDE_WINDOW',
        }, 400);
      });
      final controller = CheckInController(repo);
      await controller.refresh();
      await controller.select(controller.assignments.single);
      await controller.submit(qr, fromQr: true);
      expect(commits, 0);
      await controller.verify();
      expect(controller.preview, isNotNull);
      expect(controller.entries.single.checkedIn, false);
      expect(controller.error, 'Ngoài giờ nhận kit');
      expect(commits, 1);
      expect(controller.preview, isNotNull);
      expect(controller.entries.single.checkedIn, false);
      controller.dispose();
    },
  );

  test(
    'Controller suppresses concurrent submits and can be disposed during a request',
    () async {
      final completion = Completer<http.Response>();
      var posts = 0;
      final repo = repository((request) {
        if (request.url.path.endsWith('/staff/me')) {
          return response([assignment]);
        }
        if (request.url.path.endsWith('/check-ins')) return response([runner]);
        posts++;
        return completion.future;
      });
      final controller = CheckInController(repo);
      await controller.refresh();
      await controller.select(controller.assignments.single);
      final first = controller.submit(qr, fromQr: true);
      expect(await controller.submit(qr, fromQr: true), isNull);
      await Future<void>.delayed(Duration.zero);
      expect(posts, 1);
      controller.dispose();
      completion.complete(response(serverResult));
      await first;
    },
  );

  test('Refreshing a revoked assignment disables the selected event', () async {
    var assigned = true;
    final repo = repository(
      (request) => request.url.path.endsWith('/staff/me')
          ? response(assigned ? [assignment] : [])
          : response([runner]),
    );
    final controller = CheckInController(repo);
    await controller.refresh();
    await controller.select(controller.assignments.single);
    assigned = false;
    await controller.refresh();
    expect(controller.selected, isNull);
    expect(controller.entries, isEmpty);
    expect(await controller.submit(qr, fromQr: true), isNull);
    controller.dispose();
  });

  test(
    'Kit confirmation is step 2 after check-in, like the web scanner',
    () async {
      final calls = <http.Request>[];
      final repo = repository((request) {
        calls.add(request);
        if (request.url.path.endsWith('/staff/me')) {
          return response([assignment]);
        }
        if (request.url.path.endsWith('/check-ins')) {
          return response([
            {
              ...runner,
              'checkedIn': true,
              'checkedInAtUtc': '2026-10-22T02:30:00Z',
            },
          ]);
        }
        return response({
          'registrationId': 'registration-1',
          'bibNumber': '000123',
          'fullName': 'Nguyễn An',
          'kitCollectedAtUtc': '2026-10-22T02:31:00Z',
          'alreadyConfirmed': false,
        });
      });
      final controller = CheckInController(repo);
      await controller.refresh();
      await controller.select(controller.assignments.single);
      expect(controller.entries.single.checkedIn, isTrue);
      expect(controller.entries.single.kitCollected, isFalse);

      expect(await controller.confirmKit('registration-1'), isTrue);
      final post = calls.last;
      expect(post.method, 'POST');
      expect(post.url.path, '/api/v1/event/check-in/registration-1/kit');
      expect(post.url.queryParameters['eventId'], eventId);
      expect(
        controller.entries.single.kitCollectedAt,
        DateTime.parse('2026-10-22T02:31:00Z'),
      );
      final cached = local.read('list_$eventId')!.single;
      expect(cached['kitCollectedAtUtc'], '2026-10-22T02:31:00Z');
      controller.dispose();
    },
  );

  test('Kit confirmation needs network and is never queued', () async {
    await seed();
    final repo = repository((request) => throw http.ClientException('offline'));
    await expectLater(
      repo.confirmKit(eventId, 'registration-1'),
      throwsA(
        isA<AppException>().having(
          (e) => e.message,
          'message',
          'Xác nhận nhận kit cần kết nối mạng.',
        ),
      ),
    );
    expect(local.pending, isEmpty);
  });

  test('Shirt line never repeats the word Áo', () {
    expect(
      CheckInResult({
        'shirtType': 'Áo thun',
        'shirtSize': 'M',
        'shirtColor': 'Đỏ',
      }).shirtLine,
      'Áo thun · size M · Đỏ',
    );
    expect(CheckInResult({'shirtSize': 'M'}).shirtLine, 'Áo size M');
    expect(CheckInResult({'shirtType': ''}).shirtLine, isNull);
  });

  test('Runner kit-not-received report is read from the roster', () {
    final row = CheckInEntry({
      ...runner,
      'checkedIn': true,
      'kitCollectedAtUtc': '2026-10-22T02:31:00Z',
      'kitNotReceivedReportedAtUtc': '2026-10-22T03:00:00Z',
    });
    expect(row.kitCollected, isTrue);
    expect(
      row.kitNotReceivedReportedAt,
      DateTime.parse('2026-10-22T03:00:00Z'),
    );
  });
  test(
    'Signed v2 QR preserves registration, revision and signature for online validation',
    () {
      final raw = jsonEncode({
        'registration_id': 'registration-1',
        'event_id': eventId,
        'bib': '000123',
        'revision': 2,
        'sig': 'signed',
      });
      final input = CheckInInput.qr(eventId, raw).withPresence(true);
      expect(input.requiresOnlinePresence, isTrue);
      expect(input.toJson(), {
        'eventId': eventId,
        'qrPayload': raw,
        'confirmPresence': true,
      });
      expect(input.toJson().containsKey('bib'), isFalse);
    },
  );

  test(
    'Email group checks in each member before confirming their kit',
    () async {
      final members = List.generate(
        5,
        (i) => <String, dynamic>{
          ...runner,
          'registrationId': 'registration-$i',
          'bibNumber': '00012$i',
          'groupId': 'group-1',
          'requiresTicketClaim': true,
          'canConfirmPresence': true,
        },
      );
      final posts = <http.Request>[];
      final repo = repository((r) {
        if (r.url.path.endsWith('/staff/me')) return response([assignment]);
        if (r.url.path.endsWith('/check-ins')) return response(members);
        if (r.url.path.endsWith('/kit')) {
          final id = r.url.pathSegments[r.url.pathSegments.length - 2];
          final row = members.firstWhere((m) => m['registrationId'] == id);
          expect(row['checkedIn'], isTrue);
          row['kitCollectedAtUtc'] = '2026-12-18T02:01:00Z';
          return response({'kitCollectedAtUtc': row['kitCollectedAtUtc']});
        }
        final body = jsonDecode(r.body) as Map;
        final row = members.firstWhere((m) => m['bibNumber'] == body['bib']);
        if (r.url.path.endsWith('/preview')) {
          return response({...row, 'eventId': eventId});
        }
        posts.add(r);
        expect(body.containsKey('confirmPresence'), isFalse);
        expect(body.containsKey('proxyName'), isFalse);
        expect(body.containsKey('proxyIdNumber'), isFalse);
        row['checkedIn'] = true;
        row['checkedInAtUtc'] = '2026-12-18T02:00:00Z';
        return response({...row, 'eventId': eventId});
      });
      final c = CheckInController(repo);
      await c.refresh();
      await c.select(c.assignments.first);
      for (var i = 0; i < 3; i++) {
        await c.submit('00012$i', fromQr: false);
        expect(c.preview!.checkedIn, isFalse);
        await c.verify();
        expect(await c.confirmKit('registration-$i'), isTrue);
      }
      expect(posts, hasLength(3));
      expect(c.groupMembers.where((m) => m.checkedIn), hasLength(3));
      expect(c.groupMembers.where((m) => m.kitCollected), hasLength(3));
      expect(c.groupMembers.skip(3).every((m) => !m.checkedIn), isTrue);
      c.dispose();
    },
  );

  test(
    'Email ticket cannot receive a kit before claiming and check-in',
    () async {
      final posts = <http.Request>[];
      final newRow = <String, dynamic>{
        ...runner,
        'requiresTicketClaim': true,
        'canConfirmPresence': false,
      };
      final repo = repository((r) {
        if (r.url.path.endsWith('/staff/me')) return response([assignment]);
        if (r.url.path.endsWith('/check-ins')) return response([newRow]);
        if (r.url.path.endsWith('/preview')) {
          return response({...newRow, 'eventId': eventId});
        }
        posts.add(r);
        return response({'kitCollectedAtUtc': '2026-12-18T01:00:00Z'});
      });
      final c = CheckInController(repo);
      await c.refresh();
      await c.select(c.assignments.first);
      await c.submit('000123', fromQr: false);
      expect(await c.verify(), isNull);
      expect(posts, isEmpty);
      expect(await c.confirmKit('registration-1'), isFalse);
      expect(posts, isEmpty);
      expect(c.preview!.kitCollected, isFalse);
      expect(c.preview!.checkedIn, isFalse);
      expect(c.entries.single.checkedIn, isFalse);
      expect(local.read('list_$eventId')!.single['checkedIn'], isFalse);
      expect(local.pending, isEmpty);
      c.dispose();
    },
  );

  test(
    'Self kit pickup sends an empty handover body and never a presence request',
    () async {
      late http.Request call;
      final repo = repository((r) {
        call = r;
        return response({'kitCollectedAtUtc': '2026-12-18T01:00:00Z'});
      });
      await repo.confirmKit(eventId, 'registration-1');
      expect(call.url.path, endsWith('/registration-1/kit'));
      expect(jsonDecode(call.body), isEmpty);
    },
  );

  test(
    'New tickets cannot be queued offline through signed QR, BIB or explicit presence',
    () async {
      await seed();
      await local.write('list_$eventId', [
        {...runner, 'requiresTicketClaim': true},
      ]);
      final repo = repository((_) => throw NetworkException());
      final raw = jsonEncode({
        'registration_id': 'registration-1',
        'event_id': eventId,
        'bib': '000123',
        'revision': 2,
        'sig': 'signed',
      });
      for (final input in [
        CheckInInput.qr(eventId, raw),
        CheckInInput.manual(eventId, '000123'),
        CheckInInput.manual(eventId, '000123').withPresence(true),
      ]) {
        await expectLater(repo.checkIn(input), throwsA(isA<AppException>()));
        expect(local.pending, isEmpty);
      }
      await expectLater(
        repo.preview(CheckInInput.manual(eventId, '000123')),
        throwsA(isA<AppException>()),
      );
    },
  );
}
