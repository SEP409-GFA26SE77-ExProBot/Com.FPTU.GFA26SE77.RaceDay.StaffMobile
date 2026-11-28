import 'dart:convert';
import '../../../core/errors/app_exceptions.dart';
import 'check_in_models.dart';

class CheckInInput {
  final String eventId;
  final String? bib;
  final String? qrPayload;

  /// CCCD / giấy tờ runner khai khi đăng ký. Chỉ check-in online (máy không lưu CCCD).
  final String? idNumber;

  /// Người nhận kit hộ (họ tên + CCCD). Chỉ online.
  final String? proxyName;
  final String? proxyIdNumber;

  /// Lý do phát kit ngoài giờ nhận kit (khi máy chủ trả KIT_OUTSIDE_WINDOW).
  final String? outsideWindowReason;
  const CheckInInput._(
    this.eventId, {
    this.bib,
    this.qrPayload,
    this.idNumber,
    this.proxyName,
    this.proxyIdNumber,
    this.outsideWindowReason,
  });

  /// Mã lỗi máy chủ khi staff phát kit ngoài giờ mà chưa nhập lý do.
  static const outsideWindowCode = 'KIT_OUTSIDE_WINDOW';

  bool get hasProxy => proxyName != null;

  /// Thêm người nhận hộ và/hoặc lý do ngoài giờ vào cùng lượt tra cứu.
  CheckInInput withHandover({
    String? proxyName,
    String? proxyIdNumber,
    String? outsideWindowReason,
  }) {
    final rawName = proxyName?.trim() ?? this.proxyName;
    final name = rawName == null || rawName.isEmpty ? null : rawName;
    final rawId =
        proxyIdNumber?.replaceAll(RegExp(r'[\s.\-]'), '') ?? this.proxyIdNumber;
    final id = rawId == null || rawId.isEmpty ? null : rawId;
    if ((name == null) != (id == null)) {
      throw AppException('Nhận hộ: nhập đủ họ tên và số CCCD của người nhận.');
    }
    if (id != null && (id.length < 6 || id.length > 30)) {
      throw AppException('Số CCCD người nhận hộ không hợp lệ.');
    }
    final rawReason = outsideWindowReason?.trim() ?? this.outsideWindowReason;
    return CheckInInput._(
      eventId,
      bib: bib,
      qrPayload: qrPayload,
      idNumber: idNumber,
      proxyName: name,
      proxyIdNumber: id,
      outsideWindowReason: rawReason == null || rawReason.isEmpty
          ? null
          : rawReason,
    );
  }

  factory CheckInInput.idNumber(String eventId, String value) {
    final compact = value.replaceAll(RegExp(r'[\s.\-]'), '');
    if (compact.isEmpty) throw AppException('Vui lòng nhập số CCCD.');
    if (compact.length < 6 || compact.length > 30) {
      throw AppException('Số CCCD / giấy tờ không hợp lệ.');
    }
    return CheckInInput._(eventId, idNumber: compact);
  }

  factory CheckInInput.manual(String eventId, String value) {
    final bib = value.trim();
    if (bib.isEmpty) throw AppException('Vui lòng nhập số BIB.');
    return CheckInInput._(eventId, bib: bib);
  }

  factory CheckInInput.qr(String eventId, String value) {
    final raw = value.trim();
    // UserWeb also accepts a QR containing only a numeric BIB.
    if (RegExp(r'^\d{1,8}$').hasMatch(raw)) {
      return CheckInInput.manual(eventId, raw);
    }
    Json payload;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Json) throw const FormatException();
      payload = decoded;
    } catch (_) {
      throw AppException(
        'QR không hợp lệ. Hãy quét QR vé RaceDay hoặc nhập BIB.',
      );
    }
    final qrEvent = payload['event_id'] ?? payload['eventId'];
    if (qrEvent != null &&
        qrEvent.toString().toLowerCase() != eventId.toLowerCase()) {
      throw AppException('QR không thuộc giải đang check-in.');
    }
    final bib = payload['bib'];
    final userId = payload['user_id'];
    if ((bib is! String || bib.trim().isEmpty) &&
        (userId is! String || userId.trim().isEmpty)) {
      throw AppException(
        'QR thiếu số BIB / user_id. Vui lòng mở vé trên RunnerMobile.',
      );
    }
    // Preserve the complete QR; sending bib as well would bypass the BE event check.
    return CheckInInput._(eventId, qrPayload: raw);
  }

  String? get offlineBib {
    if (bib != null) return bib;
    if (qrPayload == null) return null;
    final value = (jsonDecode(qrPayload!) as Json)['bib'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  Json toJson() => {
    'eventId': eventId,
    if (bib != null) 'bib': bib,
    if (qrPayload != null) 'qrPayload': qrPayload,
    if (idNumber != null) 'idNumber': idNumber,
    if (proxyName != null) 'proxyName': proxyName,
    if (proxyIdNumber != null) 'proxyIdNumber': proxyIdNumber,
    if (outsideWindowReason != null) 'outsideWindowReason': outsideWindowReason,
  };
}
