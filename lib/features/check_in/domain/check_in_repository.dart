import 'dart:typed_data';

import 'check_in_input.dart';
import 'check_in_models.dart';

abstract class CheckInRepository {
  Future<Loaded<List<StaffAssignment>>> assignments();
  Future<Loaded<List<CheckInEntry>>> entries(String eventId);
  Future<Loaded<List<CheckInEntry>>> groupMembers(
    String eventId,
    String groupId,
  );
  Future<CheckInPreview> preview(CheckInInput input);
  Future<CheckInResult> checkIn(CheckInInput input);

  /// POST /check-in/{registrationId}/kit. Cần mạng; trả giờ máy chủ ghi nhận đã nhận kit.
  Future<DateTime> confirmKit(
    String eventId,
    String registrationId, {
    Json? handover,
  });
  Future<Uint8List> kitPhotoBytes(String registrationId);

  /// Ảnh giấy tờ của VĐV để staff đối chiếu. Không lưu xuống máy.
  Future<Uint8List> identityPhotoBytes(String registrationId);
  Future<List<PendingCheckIn>> pending();
  Future<bool> synchronize(Set<String> activeEventIds);
}
