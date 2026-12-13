import '../../../../core/constants/api_endpoints.dart';
import '../../../../core/errors/app_exceptions.dart';
import '../../../../core/network/api_client.dart';
import '../../../authentication/data/datasources/auth_local_data_source.dart';
import '../../../staff/data/datasources/staff_assignments_remote_data_source.dart';
import '../../domain/check_in_models.dart';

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

  Future<Json> confirmKit(String eventId, String registrationId) async {
    final data = await client.post(
      ApiEndpoints.confirmKit(eventId, registrationId),
      token: await _token(),
      timeout: const Duration(seconds: 8),
    );
    return Json.from(data as Map);
  }
}
