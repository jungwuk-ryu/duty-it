import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart'
    show Mac, SecretBox, SecretBoxAuthenticationError, SecretKeyData;
import 'package:cryptography/dart.dart' show DartAesGcm;

/// What everything of the diary is locked in: AES-256-GCM, so that whoever
/// carries it can neither read it nor change it.
///
/// How this is done byte by byte is agreed upon with the server, in its
/// `rules/duty-space.md`: every phone of an account has to come to the same.
abstract final class DiaryEnvelope {
  static const _format = 1;
  static const nonceLength = 12;
  static const _tagLength = 16;
  static const keyLength = 32;

  /// By how much something grows when it is locked.
  static const overhead = 1 + nonceLength + _tagLength;

  static final _aes = DartAesGcm.with256bits();

  /// Never used twice with the same key, but for the same content.
  static Uint8List newNonce(Random random) => randomBytes(nonceLength, random);

  static Uint8List randomBytes(int length, Random random) => Uint8List.fromList(
    [for (var i = 0; i < length; i++) random.nextInt(256)],
  );

  /// Locks [content] with [key]. It opens only for the same [bond], which says
  /// what it belongs to: nobody can put one page in the place of another.
  static Uint8List lock(
    List<int> content, {
    required Uint8List key,
    required String bond,
    required Uint8List nonce,
  }) {
    final locked = _aes.encryptSync(
      content,
      secretKeyData: SecretKeyData(key),
      nonce: nonce,
      aad: utf8.encode(bond),
    );
    return (BytesBuilder(copy: false)
          ..addByte(_format)
          ..add(nonce)
          ..add(locked.cipherText)
          ..add(locked.mac.bytes))
        .takeBytes();
  }

  /// Null where [key] is another one, where it belongs to something else, and
  /// where a later version of the app locked it in a way of its own.
  static Uint8List? open(
    Uint8List envelope, {
    required Uint8List key,
    required String bond,
  }) {
    final nonce = nonceOf(envelope);
    if (nonce == null) return null;
    final end = envelope.length - _tagLength;
    try {
      return Uint8List.fromList(
        _aes.decryptSync(
          SecretBox(
            Uint8List.sublistView(envelope, 1 + nonceLength, end),
            nonce: nonce,
            mac: Mac(Uint8List.sublistView(envelope, end)),
          ),
          secretKeyData: SecretKeyData(key),
          aad: utf8.encode(bond),
        ),
      );
    } on SecretBoxAuthenticationError {
      return null;
    }
  }

  /// Null where [envelope] is none that this version knows.
  static Uint8List? nonceOf(Uint8List envelope) =>
      envelope.length < overhead || envelope.first != _format
      ? null
      : Uint8List.fromList(Uint8List.sublistView(envelope, 1, 1 + nonceLength));
}
