import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:http/http.dart' as http;

/// Carries files between this phone and the account, byte for byte.
///
/// GetConnect makes text of every answer, which no file survives, so they go by
/// `package:http`.
class FileLine {
  FileLine({
    required this._api,
    required this._currentUid,
    http.Client Function()? open,
  }) : _open = open ?? http.Client.new;

  final ApiClient _api;
  final String? Function() _currentUid;
  final http.Client Function() _open;

  static const _patience = Duration(seconds: 20);

  /// Whose files these are, by the id in Firebase; null for a guest.
  String? get account => _currentUid();

  /// Sends [file] to [path], or asks for the one there. Without an answer,
  /// [isSignedOut] says whether that is because the sign-in is over.
  Future<({http.Response? answer, bool isSignedOut})> ask(
    String method,
    String path, {
    Uint8List? file,
    String? type,
  }) async {
    const unanswered = (answer: null, isSignedOut: false);
    const signedOut = (answer: null, isSignedOut: true);
    final address = Uri.parse('${_api.serverBaseUrl}$path');
    final account = this.account;
    final client = _open();
    try {
      for (final isAgain in const [false, true]) {
        final bearer = await _api.accessToken(refresh: isAgain);
        if (bearer == null || this.account != account) return signedOut;
        final request = http.Request(method, address)
          ..headers.addAll({
            HttpHeaders.authorizationHeader: 'Bearer $bearer',
            HttpHeaders.userAgentHeader: _api.buildUserAgent(),
            HttpHeaders.contentTypeHeader: ?type,
          });
        if (file != null) request.bodyBytes = file;
        final answer = await client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(_patience);
        // The token may only have run out.
        if (answer.statusCode == HttpStatus.unauthorized && !isAgain) continue;
        if (this.account != account) return signedOut;
        return (answer: answer, isSignedOut: false);
      }
      return signedOut;
    } on TokenUnavailableException {
      return unanswered;
    } on IOException {
      return unanswered;
    } on http.ClientException {
      return unanswered;
    } on TimeoutException {
      return unanswered;
    } finally {
      client.close();
    }
  }
}
