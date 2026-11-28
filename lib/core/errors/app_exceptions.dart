class AppException implements Exception {
  final String message;
  final int? statusCode;

  /// Mã lỗi máy chủ trả kèm `error` (ví dụ KIT_OUTSIDE_WINDOW), nếu có.
  final String? code;

  AppException(this.message, [this.statusCode, this.code]);

  @override
  String toString() => message;
}

class AuthException extends AppException {
  AuthException(super.message, [super.statusCode]);
}

class NetworkException extends AppException {
  NetworkException([
    super.message =
        'Không thể kết nối đến máy chủ. Vui lòng kiểm tra lại kết nối mạng.',
  ]);
}
