import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:http/http.dart' as http;

/// Carries the pictures that only their owner sees to the account and back,
/// each by the hash of its file.
///
/// GetConnect makes text of every answer, which no picture survives, so they
/// go by `package:http`.
class PictureLine {
  PictureLine({
    required this._api,
    required this._currentUid,
    http.Client Function()? open,
  }) : _open = open ?? http.Client.new;

  final ApiClient _api;
  final String? Function() _currentUid;
  final http.Client Function() _open;

  static const _patience = Duration(seconds: 20);

  /// Whose pictures these are, by the id in Firebase; null for a guest.
  String? get account => _currentUid();

  /// Returns null once the account has [file].
  Future<DutySyncFailure?> send(String hash, Uint8List file) async {
    final (:answer, :failure) = await _ask('PUT', hash, file: file);
    if (answer == null) return failure;
    return switch (answer.statusCode) {
      >= 200 && < 300 => null,
      HttpStatus.notFound ||
      HttpStatus.methodNotAllowed => DutySyncFailure.notOffered,
      HttpStatus.requestTimeout || >= 500 => DutySyncFailure.unreachable,
      _ => DutySyncFailure.refused,
    };
  }

  /// Both are null where the account has no such picture.
  Future<({Uint8List? file, DutySyncFailure? failure})> fetch(
    String hash,
  ) async {
    final (:answer, :failure) = await _ask('GET', hash);
    if (answer == null) return (file: null, failure: failure);
    return switch (answer.statusCode) {
      HttpStatus.ok => (file: answer.bodyBytes, failure: null),
      HttpStatus.requestTimeout ||
      HttpStatus.tooManyRequests ||
      >= 500 => (file: null, failure: DutySyncFailure.unreachable),
      _ => (file: null, failure: null),
    };
  }

  Future<({http.Response? answer, DutySyncFailure? failure})> _ask(
    String method,
    String hash, {
    Uint8List? file,
  }) async {
    const unreachable = (answer: null, failure: DutySyncFailure.unreachable);
    const signedOut = (answer: null, failure: DutySyncFailure.signedOut);
    final address = Uri.parse('${_api.serverBaseUrl}/v1/my-images/$hash');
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
            if (file != null) HttpHeaders.contentTypeHeader: 'image/webp',
          });
        if (file != null) request.bodyBytes = file;
        final answer = await client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(_patience);
        // The token may only have run out.
        if (answer.statusCode == HttpStatus.unauthorized && !isAgain) continue;
        if (this.account != account) return signedOut;
        return (answer: answer, failure: null);
      }
      return signedOut;
    } on TokenUnavailableException {
      return unreachable;
    } on IOException {
      return unreachable;
    } on http.ClientException {
      return unreachable;
    } on TimeoutException {
      return unreachable;
    } finally {
      client.close();
    }
  }
}
