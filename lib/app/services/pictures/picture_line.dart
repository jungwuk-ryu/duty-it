import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/pictures/file_line.dart';
import 'package:http/http.dart' as http;

/// Carries the pictures that only their owner sees to the account and back,
/// each by the hash of its file.
class PictureLine {
  PictureLine({
    required ApiClient api,
    required String? Function() currentUid,
    http.Client Function()? open,
  }) : _line = FileLine(api: api, currentUid: currentUid, open: open);

  final FileLine _line;

  /// Whose pictures these are, by the id in Firebase; null for a guest.
  String? get account => _line.account;

  static String _path(String hash) => '/v1/my-images/$hash';

  static DutySyncFailure _unanswered({required bool isSignedOut}) =>
      isSignedOut ? DutySyncFailure.signedOut : DutySyncFailure.unreachable;

  /// Returns null once the account has [file].
  Future<DutySyncFailure?> send(String hash, Uint8List file) async {
    final (:answer, :isSignedOut) = await _line.ask(
      'PUT',
      _path(hash),
      file: file,
      type: 'image/webp',
    );
    if (answer == null) return _unanswered(isSignedOut: isSignedOut);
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
    final (:answer, :isSignedOut) = await _line.ask('GET', _path(hash));
    if (answer == null) {
      return (file: null, failure: _unanswered(isSignedOut: isSignedOut));
    }
    return switch (answer.statusCode) {
      HttpStatus.ok => (file: answer.bodyBytes, failure: null),
      HttpStatus.requestTimeout ||
      HttpStatus.tooManyRequests ||
      >= 500 => (file: null, failure: DutySyncFailure.unreachable),
      _ => (file: null, failure: null),
    };
  }
}
