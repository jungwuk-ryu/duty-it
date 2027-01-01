import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/pictures/file_line.dart';

/// Why something about the locked diary did not go through.
enum DiaryTrouble {
  /// No answer, or one that says the server is in trouble.
  unreachable,

  /// The server has nothing of the kind, or this phone is signed in the way it
  /// was before phones had a name of their own.
  notOffered,

  /// The server does not take it as it is.
  refused,

  /// The sign-in is over.
  signedOut,

  /// This phone has to be given the password again.
  locked,

  /// Another phone turned the diary off, or began a new one.
  changed,

  /// Another phone was the first to turn it on.
  alreadyOn,

  /// Another phone was the first to change the password or the recovery code.
  keysChanged,

  /// The password or the recovery code is another one.
  wrongSecret,

  /// This phone has no room for the photos.
  full,

  /// A later version of the app wrote pages that this one cannot read.
  outdated;

  static DiaryTrouble of(int? status, String? code) => switch ((status, code)) {
    (HttpStatus.conflict, 'DIARY_LOCKED') => locked,
    (HttpStatus.conflict, 'DIARY_VAULT_CHANGED') => changed,
    (HttpStatus.conflict, 'DIARY_ALREADY_ON') => alreadyOn,
    (HttpStatus.conflict, 'DIARY_KEYS_CHANGED') => keysChanged,
    (HttpStatus.notFound || HttpStatus.methodNotAllowed, _) => notOffered,
    (
      null ||
          HttpStatus.unauthorized ||
          HttpStatus.requestTimeout ||
          HttpStatus.tooManyRequests,
      _,
    ) =>
      unreachable,
    (final status?, _) when status >= 400 && status < 500 => refused,
    _ => unreachable,
  };
}

/// The locked diary in the account, as the server tells of it.
class DiaryVaultRecord {
  const DiaryVaultRecord({
    required this.vaultId,
    required this.keyVersion,
    required this.passwordKey,
    required this.recoveryKey,
    required this.count,
    required this.isOpen,
  });

  factory DiaryVaultRecord.fromValue(Map<String, dynamic> value) =>
      DiaryVaultRecord(
        vaultId: value['vaultId'] as String,
        keyVersion: value['keyVersion'] as int,
        passwordKey: LockedKey.fromValue(
          value['passwordKey'] as Map<String, dynamic>,
        ),
        recoveryKey: LockedKey.fromValue(
          value['recoveryKey'] as Map<String, dynamic>,
        ),
        count: value['entryCount'] as int,
        isOpen: value['open'] == true,
      );

  final String vaultId;

  /// How often the password or the recovery code was changed.
  final int keyVersion;
  final LockedKey passwordKey;
  final LockedKey recoveryKey;

  /// How many pages there are.
  final int count;

  /// Whether this phone was given the password.
  final bool isOpen;
}

/// What came back: something, or why there is nothing.
typedef DiaryAnswer<T> = ({T? value, DiaryTrouble? trouble});

/// The account's side of the locked diary, as this phone reaches it.
class DiaryAccount {
  DiaryAccount({required this._api, required this._currentUid, FileLine? files})
    : _givenFiles = files;

  final ApiClient _api;
  final String? Function() _currentUid;
  final FileLine? _givenFiles;
  late final _files =
      _givenFiles ?? FileLine(api: _api, currentUid: _currentUid);

  static const _vaultPath = '/v1/diary/vault';

  /// Has this phone be signed in under a name of its own. It may have been
  /// signed in since before the server knew of such.
  Future<DiaryTrouble?> _prepare(String? uid) async {
    if (uid == null) return DiaryTrouble.signedOut;
    if (_api.isSignedInAsDevice) return null;
    final login = await _api.loginAndRefreshToken();
    if (_currentUid() != uid) return DiaryTrouble.signedOut;
    if (login is RequestFail) return _troubleOf(login);
    return _api.isSignedInAsDevice ? null : DiaryTrouble.notOffered;
  }

  static DiaryTrouble _troubleOf(RequestResult<Object?> result) {
    if (SessionEnd.of(result) != null) return DiaryTrouble.signedOut;
    if (result is! RequestFail) return DiaryTrouble.unreachable;
    final code = result.serverFail?.code;
    // Said of a phone without a name.
    if (code == 'CONFLICT') return DiaryTrouble.notOffered;
    return DiaryTrouble.of(result.response?.statusCode, code);
  }

  Future<DiaryAnswer<T>> _ask<T>(
    String method,
    String path, {
    Object? body,
    required T Function(Object? answer) read,
  }) async {
    final uid = _currentUid();
    if (await _prepare(uid) case final trouble?) {
      return (value: null, trouble: trouble);
    }
    final result = await _api.ask(method, path, body: body, read: read);
    if (_currentUid() != uid) {
      return (value: null, trouble: DiaryTrouble.signedOut);
    }
    return switch (result) {
      RequestSuccess(:final data) => (value: data, trouble: null),
      _ => (value: null, trouble: _troubleOf(result)),
    };
  }

  static DiaryVaultRecord _readVault(Object? answer) =>
      DiaryVaultRecord.fromValue(answer as Map<String, dynamic>);

  /// The diary in the account. Neither it nor any trouble where there is none.
  Future<DiaryAnswer<DiaryVaultRecord>> find() async {
    final (:value, :trouble) = await _ask('GET', _vaultPath, read: _readVault);
    return (
      value: value,
      trouble: trouble == DiaryTrouble.notOffered && _api.isSignedInAsDevice
          ? null
          : trouble,
    );
  }

  /// Turns the diary on, open on this phone. The same once more is as good, for
  /// when no answer came.
  Future<DiaryAnswer<DiaryVaultRecord>> turnOn({
    required String vaultId,
    required LockedKey passwordKey,
    required LockedKey recoveryKey,
  }) => _ask(
    'POST',
    _vaultPath,
    body: {
      'vaultId': vaultId,
      'passwordKey': passwordKey.toValue(),
      'recoveryKey': recoveryKey.toValue(),
    },
    read: _readVault,
  );

  /// Says that this phone was given the password.
  Future<DiaryTrouble?> open(String vaultId) async => (await _ask(
    'POST',
    '$_vaultPath/open',
    body: {'vaultId': vaultId},
    read: (_) => true,
  )).trouble;

  /// Has the key of the diary be locked with another password or recovery code.
  Future<DiaryAnswer<DiaryVaultRecord>> changeKeys({
    required String vaultId,
    required int keyVersion,
    LockedKey? passwordKey,
    LockedKey? recoveryKey,
  }) => _ask(
    'PUT',
    '$_vaultPath/keys',
    body: {
      'vaultId': vaultId,
      'keyVersion': keyVersion,
      'passwordKey': ?passwordKey?.toValue(),
      'recoveryKey': ?recoveryKey?.toValue(),
    },
    read: _readVault,
  );

  /// Drops everything of the diary from the account.
  Future<DiaryTrouble?> turnOff(String vaultId) async => (await _ask(
    'DELETE',
    '$_vaultPath?vaultId=$vaultId',
    read: (_) => true,
  )).trouble;

  /// Has another device of the account ask for the password again.
  Future<DiaryTrouble?> lock(int deviceId) async => (await _ask(
    'DELETE',
    '$_vaultPath/open/$deviceId',
    read: (_) => true,
  )).trouble;

  /// Sends pages and takes those that changed elsewhere.
  Future<DiaryAnswer<Map<String, dynamic>>> sync(
    Map<String, dynamic> request,
  ) => _ask(
    'POST',
    '/v1/diary/sync',
    body: request,
    read: (answer) => answer as Map<String, dynamic>,
  );

  // ---------- Photos ----------

  Future<DiaryAnswer<Uint8List>> _askFile(
    String method,
    String hash, {
    Uint8List? file,
  }) async {
    if (await _prepare(_currentUid()) case final trouble?) {
      return (value: null, trouble: trouble);
    }
    final (:answer, :isSignedOut) = await _files.ask(
      method,
      '/v1/diary/photos/$hash',
      file: file,
      type: file == null ? null : 'application/octet-stream',
    );
    if (answer == null) {
      return (
        value: null,
        trouble: isSignedOut
            ? DiaryTrouble.signedOut
            : DiaryTrouble.unreachable,
      );
    }
    final status = answer.statusCode;
    if (status >= 200 && status < 300) {
      return (value: answer.bodyBytes, trouble: null);
    }
    String? code;
    try {
      code = switch (jsonDecode(utf8.decode(answer.bodyBytes))) {
        {'code': final String code} => code,
        _ => null,
      };
    } on FormatException {
      // Said by something on the way there.
    }
    return (value: null, trouble: DiaryTrouble.of(status, code));
  }

  /// Has the account keep the [envelope] of a photo by its hash.
  Future<DiaryTrouble?> sendPhoto(String hash, Uint8List envelope) async =>
      (await _askFile('PUT', hash, file: envelope)).trouble;

  Future<DiaryAnswer<Uint8List>> fetchPhoto(String hash) =>
      _askFile('GET', hash);
}
