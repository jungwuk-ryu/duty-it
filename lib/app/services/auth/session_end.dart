import 'dart:io';

import 'package:duty_it/app/api_client.dart';

/// Why the server ended the sign-in of this phone. Nothing else does: a server
/// that is down or gives no answer has refused nobody.
enum SessionEnd {
  expired('LOGIN_EXPIRED', '로그인이 끝났어요.'),
  signedOutElsewhere('DEVICE_SIGNED_OUT', '다른 기기에서 이 기기를 로그아웃했어요.');

  const SessionEnd(this.code, this.message);

  final String code;
  final String message;

  static SessionEnd? of(RequestResult<Object?> result) {
    if (result is! RequestFail ||
        result.response?.statusCode != HttpStatus.unauthorized) {
      return null;
    }
    final code = result.serverFail?.code;
    return values.where((end) => end.code == code).firstOrNull;
  }
}
