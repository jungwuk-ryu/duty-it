import 'dart:isolate';
import 'dart:typed_data';

import 'package:duty_it/app/core/diary/locked_key.dart';

/// Locks the key of a diary with a password or a recovery code, and opens it
/// again. Each takes a second or more, on purpose, so it is done beside what is
/// on the screen.
class KeyLocker {
  const KeyLocker();

  Future<LockedKey> lock(
    Uint8List key, {
    required String vaultId,
    required DiarySecret way,
    required String secret,
  }) => Isolate.run(
    () => LockedKey.lock(key, vaultId: vaultId, way: way, secret: secret),
  );

  /// Null where [secret] is not the one.
  Future<Uint8List?> open(
    LockedKey locked, {
    required String vaultId,
    required DiarySecret way,
    required String secret,
  }) => Isolate.run(
    () => locked.open(vaultId: vaultId, way: way, secret: secret),
  );
}
