import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/services/diary/diary_safe.dart';
import 'package:duty_it/app/services/diary/key_locker.dart';
import 'package:flutter/services.dart';

/// The phone's safe, which stays when the app is closed.
class FakeSafe implements DiarySafe {
  DiaryKey? key;

  /// Whether the phone says nothing, as before it was first unlocked.
  bool isShut = false;

  /// Whether it takes nothing.
  bool isFull = false;

  /// Holds back what it says until it is completed.
  Completer<void>? holdsBack;

  @override
  Future<DiaryKey?> read() async {
    await holdsBack?.future;
    return isShut ? throw PlatformException(code: 'safe') : key;
  }

  @override
  Future<void> keep(DiaryKey key) async =>
      isFull ? throw PlatformException(code: 'safe') : this.key = key;

  @override
  Future<void> drop() async => key = null;
}

/// Locks keys as nobody should: at once, and with the secret beside them.
class QuickLocker implements KeyLocker {
  QuickLocker();

  /// Whether the phone has no memory left for it.
  bool isOut = false;

  @override
  Future<LockedKey> lock(
    Uint8List key, {
    required String vaultId,
    required DiarySecret way,
    required String secret,
  }) async => isOut
      ? throw const OutOfMemoryError()
      : LockedKey(
          salt: utf8.encode('$vaultId/${way.name}/$secret'),
          memoryKib: 65536,
          iterations: 3,
          parallelism: 1,
          wrapped: key,
        );

  @override
  Future<Uint8List?> open(
    LockedKey locked, {
    required String vaultId,
    required DiarySecret way,
    required String secret,
  }) async => isOut
      ? throw const OutOfMemoryError()
      : utf8.decode(locked.salt) == '$vaultId/${way.name}/$secret'
      ? locked.wrapped
      : null;
}
