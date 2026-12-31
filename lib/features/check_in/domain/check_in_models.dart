typedef Json = Map<String, dynamic>;

class StaffAssignment {
  final Json data;
  StaffAssignment(Json data) : data = Map.unmodifiable(data);
  String get eventId => data['eventId'] as String;
  String get eventName => data['eventName'] as String? ?? 'Giải chạy';
  String get role => switch (data['role']?.toString().trim().toLowerCase()) {
    'race-staff' ||
    'racestaff' ||
    'race_staff' ||
    'coordinator' ||
    'volunteer' => 'race-staff',
    final String value => value,
    _ => '',
  };
  String get status => data['status'] as String? ?? '';
  String? get stationLabel => data['stationLabel'] as String?;

  /// Race-staff on duty "Xe chốt đoàn" (station `duty:broom`).
  bool get isBroomWagon =>
      data['stationId'] == 'duty:broom' ||
      (data['stations'] is List &&
          (data['stations'] as List).any(
            (station) => station is Map && station['stationId'] == 'duty:broom',
          ));

  /// Only photographers and the broom wagon share GPS; other race-staff are
  /// not tracked.
  bool get sendsGps => role == 'photographer' || isBroomWagon;
  String? get eventDate => data['eventDate'] as String?;
  String? get endDate => data['endDate'] as String?;
  String? get startTime => data['startTime'] as String?;

  /// `ongoing` / `upcoming` / `past` do server tính theo giờ Việt Nam.
  String? get phase => data['phase'] as String?;
  String get roleLabel => switch (role) {
    'race-staff' => 'Nhân sự giải chạy',
    'photographer' => 'Nhiếp ảnh gia',
    _ => 'Chưa xác định vai trò',
  };
}

class CheckInEntry {
  final Json data;
  CheckInEntry(Json data) : data = Map.unmodifiable(data);
  String get registrationId => data['registrationId'] as String;
  String get bibNumber => data['bibNumber'] as String? ?? '';
  String get fullName => data['fullName'] as String? ?? '';
  String? get groupId => data['groupId'] as String?;
  bool get isProxy => data['isProxy'] == true;
  bool get requiresTicketClaim => data['requiresTicketClaim'] == true;
  bool get canConfirmPresence =>
      !requiresTicketClaim || data['canConfirmPresence'] == true;
  String get ticketLabel => groupId == null
      ? 'Vé cá nhân'
      : isProxy
      ? 'Vé nhóm · Đăng ký hộ'
      : 'Vé nhóm · Chính chủ';
  String get registrationStatusLabel => switch (status) {
    'pending_payment' => 'Chờ thanh toán',
    'pending_approval' => 'Chờ duyệt hồ sơ',
    'confirmed' => 'Đã xác nhận',
    'rejected' => 'Hồ sơ bị từ chối',
    'cancelled' => 'Đã hủy',
    'finished' => 'Đã hoàn thành',
    _ => 'Chưa đủ điều kiện check-in',
  };
  String get status => data['status'] as String? ?? '';
  bool get checkedIn => data['checkedIn'] == true;
  DateTime? get checkedInAt =>
      DateTime.tryParse(data['checkedInAtUtc']?.toString() ?? '');

  /// Phát kit và có mặt tại giải là hai mốc riêng với vé nhận qua email.
  DateTime? get kitCollectedAt =>
      DateTime.tryParse(data['kitCollectedAtUtc']?.toString() ?? '');
  bool get kitCollected => kitCollectedAt != null;

  /// Runner bấm «Chưa nhận kit» sau khi staff xác nhận.
  DateTime? get kitNotReceivedReportedAt =>
      DateTime.tryParse(data['kitNotReceivedReportedAtUtc']?.toString() ?? '');

  static final _kmInLabel = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*km\b',
    caseSensitive: false,
  );
  double? get distanceKm {
    final value = data['distanceKm'];
    if (value is num) return value.toDouble();
    // Older cached rows can contain only a display label.
    final km = _kmInLabel.firstMatch(distanceLabel)?.group(1);
    return km == null ? null : double.tryParse(km.replaceAll(',', '.'));
  }

  String get distanceLabel =>
      data['distanceLabel'] as String? ??
      (data['distanceKm'] != null
          ? '${data['distanceKm']} km'
          : 'Chưa có cự ly');
}

class CheckInPreview extends CheckInEntry {
  CheckInPreview(super.data);
  String get eventId => data['eventId'] as String;
  String? get idNumber => data['idNumber'] as String?;
  bool get fromCache => data['fromCache'] == true;
  bool get isPassport => data['identityDocumentType'] == 'passport';

  /// «01/01/2000 · Nam»; rỗng khi lấy từ danh sách đã lưu trên máy.
  String get birthAndGender {
    final birth = (data['dateOfBirth'] as String? ?? '').split('T').first;
    final gender = data['gender'] as String? ?? '';
    return [
      birth.split('-').reversed.join('/'),
      const {
            'male': 'Nam',
            'female': 'Nữ',
            'other': 'Khác',
          }[gender.toLowerCase()] ??
          gender,
    ].where((part) => part.isNotEmpty).join(' · ');
  }
}

class CheckInResult extends CheckInEntry {
  CheckInResult(super.data);
  String get eventId => data['eventId'] as String;
  bool get alreadyCheckedIn => data['alreadyCheckedIn'] == true;
  bool get pendingSync => status == 'pending_sync';
  bool get fromCache => data['fromCache'] == true;
  String? get shirtType => data['shirtType'] as String?;
  String? get shirtSize => data['shirtSize'] as String?;
  String? get shirtColor => data['shirtColor'] as String?;
  String? get proxyName => data['proxyName'] as String?;
  String? get proxyIdNumberLast4 => data['proxyIdNumberLast4'] as String?;

  /// "Áo thun · size M · Đỏ" hoặc null khi đăng ký không có thông tin áo.
  String? get shirtLine {
    final parts = [
      shirtType,
      if (shirtSize != null && shirtSize!.isNotEmpty) 'size $shirtSize',
      shirtColor,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    if (parts.isEmpty) return null;
    return parts.startsWith('Áo') ? parts : 'Áo $parts';
  }

  @override
  bool get checkedIn => !pendingSync;
}

class PendingCheckIn {
  final Json data;
  PendingCheckIn(Json data) : data = Map.unmodifiable(data);
  String get registrationId => data['registrationId'] as String;
  String get eventId => data['eventId'] as String;
  String get bib => data['bib'] as String;
  String get fullName => data['fullName'] as String;
  String? get error => data['error'] as String?;
  Json get request => {
    'eventId': eventId,
    if (data['qrPayload'] != null)
      'qrPayload': data['qrPayload']
    else
      'bib': bib,
    // Giờ quét thật: máy chủ dùng để xét giờ nhận kit.
    if (data['createdAtUtc'] != null) 'capturedAtUtc': data['createdAtUtc'],
  };
}

class Loaded<T> {
  final T value;
  final bool offline;
  const Loaded(this.value, {this.offline = false});
}
