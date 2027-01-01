import 'dart:convert';

import 'package:flutter/services.dart';

/// The key of a locked diary, and which one it opens.
typedef DiaryKey = ({String vaultId, Uint8List bytes});

/// Keeps the key of the locked diary on this phone: apart from everything else
/// the app has, so that no backup takes it to another one.
class DiarySafe {
  const DiarySafe();

  static const _channel = MethodChannel('com.dutyit.app/safe');

  /// Null where there is none. Throws where the phone does not tell, as before
  /// it was first unlocked.
  Future<DiaryKey?> read() async {
    final kept = await _channel.invokeMethod<String>('read');
    if (kept == null) return null;
    final at = kept.indexOf(':');
    try {
      return at < 0
          ? null
          : (
              vaultId: kept.substring(0, at),
              bytes: base64Decode(kept.substring(at + 1)),
            );
    } on FormatException {
      return null;
    }
  }

  Future<void> keep(DiaryKey key) => _channel.invokeMethod<void>(
    'keep',
    '${key.vaultId}:${base64Encode(key.bytes)}',
  );

  Future<void> drop() => _channel.invokeMethod<void>('drop');
}
