import 'check_in_models.dart';

enum IdentityTone { match, warning, look }

/// Dòng trạng thái ở khung đối chiếu, cho staff biết có cần xem kỹ ảnh giấy tờ không.
/// Giữ giống `src/lib/identity-check.ts` của UserWeb và admin-fe.
class IdentityCheck {
  final IdentityTone tone;
  final String text;

  /// Chữ trên nút xem ảnh; null = không có ảnh để xem.
  final String? photoLabel;
  const IdentityCheck._(this.tone, this.text, [this.photoLabel]);

  static const _fieldLabels = {
    'fullName': 'Họ tên',
    'dateOfBirth': 'Ngày sinh',
    'gender': 'Giới tính',
    'idNumber': 'Số CCCD',
  };

  factory IdentityCheck.of(CheckInPreview runner) {
    if (runner.fromCache) {
      return const IdentityCheck._(
        IdentityTone.warning,
        'Đang mất mạng nên không xem được ảnh giấy tờ, hãy xem giấy tờ thật',
      );
    }
    if (runner.data['hasIdentityPhoto'] != true) {
      return const IdentityCheck._(
        IdentityTone.warning,
        'Chưa có ảnh giấy tờ, hãy xem giấy tờ thật',
      );
    }
    final document = runner.isPassport ? 'hộ chiếu' : 'CCCD';
    final photoLabel = 'Xem ảnh $document';
    if (runner.data['isGuardianDocument'] == true) {
      return IdentityCheck._(
        IdentityTone.look,
        'Ảnh là giấy tờ của người giám hộ, hãy đối chiếu với người đi cùng',
        photoLabel,
      );
    }
    if (runner.isPassport || runner.data['identityQrRead'] != true) {
      return IdentityCheck._(
        IdentityTone.look,
        'Hãy xem ảnh $document để đối chiếu',
        photoLabel,
      );
    }
    final different = [
      for (final field in runner.data['identityMismatches'] as List? ?? [])
        _fieldLabels[field] ?? '$field',
    ];
    if (different.isEmpty) {
      return IdentityCheck._(
        IdentityTone.match,
        'Thông tin khớp với ảnh CCCD',
        photoLabel,
      );
    }
    // Chỉ viết hoa ô đầu: «Họ tên, ngày sinh khác với ảnh CCCD».
    final names = [
      different.first,
      for (final name in different.skip(1))
        name[0].toLowerCase() + name.substring(1),
    ].join(', ');
    return IdentityCheck._(
      IdentityTone.warning,
      '$names khác với ảnh CCCD',
      photoLabel,
    );
  }
}
