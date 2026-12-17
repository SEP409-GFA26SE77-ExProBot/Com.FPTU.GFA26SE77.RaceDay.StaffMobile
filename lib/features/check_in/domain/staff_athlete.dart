import 'check_in_models.dart';

class StaffAthlete {
  final Json data;
  StaffAthlete(Json data) : data = Map.unmodifiable(data);
  String get id => data['id'] as String;
  String get distanceId => data['distanceId'] as String;
  String get fullName => data['fullName'] as String? ?? '';
  String get bib => data['bibNumber'] as String? ?? '';
  String get distance => data['distanceLabel'] as String? ?? 'Chưa có cự ly';
  String get status => data['status'] as String? ?? '';
  bool get checkedIn => data['checkedInAtUtc'] != null;
  bool get canLookup =>
      bib.trim().isNotEmpty && ['confirmed', 'finished'].contains(status);
}

String staffAthleteStatus(String? status) =>
    const {
      'pending_payment': 'Chờ thanh toán',
      'pending_approval': 'Chờ duyệt hồ sơ',
      'confirmed': 'Đã xác nhận',
      'rejected': 'Hồ sơ bị từ chối',
      'cancelled': 'Đã hủy',
      'finished': 'Đã hoàn thành',
      'not_started': 'Chưa xuất phát',
      'running': 'Đang chạy',
      'dns': 'Không xuất phát',
      'dnf': 'Không hoàn thành',
      'dq': 'Bị loại',
    }[status] ??
    'Chưa cập nhật';

String normalizeAthleteSearch(String value) {
  var text = value.trim().toLowerCase().replaceAll(
    RegExp(r'[\u0300-\u036f]'),
    '',
  );
  for (final e in const {
    'a': 'àáảãạăằắẳẵặâầấẩẫậ',
    'e': 'èéẻẽẹêềếểễệ',
    'i': 'ìíỉĩị',
    'o': 'òóỏõọôồốổỗộơờớởỡợ',
    'u': 'ùúủũụưừứửữự',
    'y': 'ỳýỷỹỵ',
    'd': 'đ',
  }.entries) {
    text = text.replaceAll(RegExp('[${e.value}]'), e.key);
  }
  return text;
}

List<StaffAthlete> filterStaffAthletes(
  List<StaffAthlete> rows, {
  String query = '',
  String distanceId = '',
  String checkIn = 'all',
}) {
  final term = normalizeAthleteSearch(query);
  final result = rows
      .where(
        (r) =>
            (distanceId.isEmpty || r.distanceId == distanceId) &&
            (checkIn == 'all' || r.checkedIn == (checkIn == 'in')) &&
            normalizeAthleteSearch('${r.bib} ${r.fullName}').contains(term),
      )
      .toList();
  result.sort((a, b) {
    if (a.bib.isEmpty != b.bib.isEmpty) return a.bib.isEmpty ? 1 : -1;
    final an = int.tryParse(a.bib), bn = int.tryParse(b.bib);
    final bib = an != null && bn != null
        ? an.compareTo(bn)
        : a.bib.compareTo(b.bib);
    return bib != 0 ? bib : a.fullName.compareTo(b.fullName);
  });
  return result;
}
