import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/network/api_client.dart';
import '../../../authentication/data/datasources/auth_local_data_source.dart';
import '../../../staff/data/datasources/staff_assignments_remote_data_source.dart';
import '../../domain/check_in_models.dart';
import '../../domain/staff_athlete.dart';

class CheckInRemoteDataSource {
  final ApiClient client;
  final AuthLocalDataSource session;
  CheckInRemoteDataSource({ApiClient? client, AuthLocalDataSource? session})
    : client = client ?? ApiClient(),
      session = session ?? AuthLocalDataSourceImpl();

  Future<String> _token() async {
    final user = await session.getSavedUser();
    if (user == null) {
      ApiClient.onSessionExpired?.call();
      throw AuthException(
        'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
        401,
      );
    }
    return user.token;
  }

  Future<List<StaffAssignment>> assignments() async =>
      StaffAssignmentsRemoteDataSource(client).load(await _token());

  Future<List<StaffAthlete>> athletes(String eventId) async {
    final data = await client.get(
      ApiEndpoints.staffAthletes(eventId),
      token: await _token(),
    );
    return (data as List)
        .map((r) => StaffAthlete(Json.from(r as Map)))
        .toList();
  }

  Future<Json> athleteProfile(String eventId, StaffAthlete athlete) async {
    if (!athlete.canLookup) {
      throw AppException(
        'VĐV cần có BIB và được xác nhận hoặc hoàn thành giải để tra cứu.',
      );
    }
    final data = Json.from(
      await client.get(
            ApiEndpoints.staffAthleteProfile(
              eventId,
              athlete.bib.trim(),
              athlete.distanceId,
            ),
            token: await _token(),
          )
          as Map,
    );
    if (data['registrationId'] != athlete.id ||
        data['eventId'] != eventId ||
        data['distanceId'] != athlete.distanceId ||
        data['bibNumber'] != athlete.bib.trim()) {
      throw AppException(
        'Hồ sơ không khớp với đăng ký. Vui lòng làm mới danh sách.',
      );
    }
    return data;
  }

  Future<List<CheckInEntry>> entries(String eventId, {String? groupId}) async {
    final data = await client.get(
      ApiEndpoints.checkIns(eventId, groupId: groupId),
      token: await _token(),
    );
    return (data as List)
        .map((e) => CheckInEntry(Json.from(e as Map)))
        .toList();
  }

  Future<CheckInPreview> preview(Json body) async {
    final data = await client.post(
      '${ApiEndpoints.checkIn}/preview',
      token: await _token(),
      body: body,
      timeout: const Duration(seconds: 8),
    );
    return CheckInPreview(Json.from(data as Map));
  }

  Future<CheckInResult> checkIn(Json body) async {
    final data = await client.post(
      ApiEndpoints.checkIn,
      token: await _token(),
      body: body,
      timeout: const Duration(seconds: 8),
    );
    return CheckInResult(Json.from(data as Map));
  }

  Future<Uint8List> kitPhoto(String registrationId) async => client.imageBytes(
    ApiEndpoints.kitPhoto(registrationId),
    token: await _token(),
  );

  Future<Uint8List> identityPhoto(String registrationId) async => client
      .imageBytes(
        ApiEndpoints.identityPhoto(registrationId),
        token: await _token(),
      );

  Future<List<Json>> kitSupport(String eventId) async {
    final data = await client.get(
      '${ApiEndpoints.baseUrl}/api/v1/event/kit-support?eventId=${Uri.encodeComponent(eventId)}',
      token: await _token(),
    );
    return (data as List).map((row) => Json.from(row as Map)).toList();
  }

  Future<Uint8List> kitResolutionPhoto(
    String registrationId,
  ) async => client.imageBytes(
    '${ApiEndpoints.baseUrl}/api/v1/event/registrations/${Uri.encodeComponent(registrationId)}/kit-support/photo',
    token: await _token(),
  );

  Future<Json> resolveKitSupport(
    String eventId,
    String registrationId,
    String outcome,
    String note, {
    Uint8List? photo,
  }) async {
    final data = await client.postMultipart(
      '${ApiEndpoints.baseUrl}/api/v1/event/kit-support/${Uri.encodeComponent(registrationId)}/resolve?eventId=${Uri.encodeComponent(eventId)}',
      token: await _token(),
      fields: {'outcome': outcome, 'note': note},
      files: [
        if (photo != null)
          http.MultipartFile.fromBytes(
            'file',
            photo,
            filename: 'kit-support.jpg',
          ),
      ],
    );
    return Json.from(data as Map);
  }

  Future<Json> confirmKit(
    String eventId,
    String registrationId, {
    Json? handover,
  }) async {
    final token = await _token();
    final photo = handover?['photo'] as List<int>?;
    if (photo != null) {
      final data = await client.postMultipart(
        ApiEndpoints.confirmKit(eventId, registrationId, withPhoto: true),
        token: token,
        fields: const {},
        files: [
          http.MultipartFile.fromBytes(
            'file',
            photo,
            filename: 'kit-photo.jpg',
          ),
        ],
      );
      return Json.from(data as Map);
    }
    final data = await client.post(
      ApiEndpoints.confirmKit(eventId, registrationId),
      token: token,
      body: handover ?? {},
      timeout: const Duration(seconds: 8),
    );
    return Json.from(data as Map);
  }
}
