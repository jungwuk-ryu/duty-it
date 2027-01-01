import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart' show SecretKey;
import 'package:cryptography/dart.dart' show DartArgon2id;
import 'package:duty_it/app/core/diary/diary_envelope.dart';

/// What opens the diary on another phone.
enum DiarySecret { password, recovery }

/// The key of a diary, locked with the password or with the recovery code. The
/// account keeps it for the other phones, and can do nothing with it.
class LockedKey {
  const LockedKey({
    required this.salt,
    required this.memoryKib,
    required this.iterations,
    required this.parallelism,
    required this.wrapped,
  });

  factory LockedKey.fromValue(Map<String, dynamic> value) => LockedKey(
    salt: base64Decode(value['salt'] as String),
    memoryKib: value['memoryKib'] as int,
    iterations: value['iterations'] as int,
    parallelism: value['parallelism'] as int,
    wrapped: base64Decode(value['wrappedKey'] as String),
  );

  Map<String, dynamic> toValue() => {
    'salt': base64Encode(salt),
    'memoryKib': memoryKib,
    'iterations': iterations,
    'parallelism': parallelism,
    'wrappedKey': base64Encode(wrapped),
  };

  final Uint8List salt;

  /// How hard it is to try one password after the other. A later version may
  /// make it harder, so what the account says goes.
  final int memoryKib;
  final int iterations;
  final int parallelism;
  final Uint8List wrapped;

  /// Locks [key], which takes a phone about a second: that is what keeps
  /// anybody from trying all the passwords there are.
  static Future<LockedKey> lock(
    Uint8List key, {
    required String vaultId,
    required DiarySecret way,
    required String secret,
    Random? random,
  }) async {
    final source = random ?? Random.secure();
    final salt = DiaryEnvelope.randomBytes(16, source);
    const memoryKib = 65536;
    const iterations = 3;
    const parallelism = 1;
    return LockedKey(
      salt: salt,
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
      wrapped: DiaryEnvelope.lock(
        key,
        key: await derive(
          secret,
          salt: salt,
          memoryKib: memoryKib,
          iterations: iterations,
          parallelism: parallelism,
        ),
        bond: _bond(vaultId, way),
        nonce: DiaryEnvelope.newNonce(source),
      ),
    );
  }

  /// The key of the diary; null where [secret] is not the one. Takes about a
  /// second as well.
  Future<Uint8List?> open({
    required String vaultId,
    required DiarySecret way,
    required String secret,
  }) async => DiaryEnvelope.open(
    wrapped,
    key: await derive(
      secret,
      salt: salt,
      memoryKib: memoryKib,
      iterations: iterations,
      parallelism: parallelism,
    ),
    bond: _bond(vaultId, way),
  );

  static String _bond(String vaultId, DiarySecret way) =>
      'duit-diary-key:v1:$vaultId:${way.name}';

  static Future<Uint8List> derive(
    String secret, {
    required Uint8List salt,
    required int memoryKib,
    required int iterations,
    required int parallelism,
  }) async {
    final made = await DartArgon2id(
      parallelism: parallelism,
      memory: memoryKib,
      iterations: iterations,
      hashLength: DiaryEnvelope.keyLength,
    ).deriveKey(secretKey: SecretKey(utf8.encode(secret)), nonce: salt);
    return Uint8List.fromList(await made.extractBytes());
  }
}
