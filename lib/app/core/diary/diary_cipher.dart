import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:duty_it/app/core/diary/diary_envelope.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';

/// Locks the pages and photos of one diary for the way to the account, and
/// opens what comes from there.
class DiaryCipher {
  DiaryCipher({required this.vaultId, required this.key, Random? random})
    : _random = random ?? Random.secure();

  /// Which diary it is. Turned off and on again it is another one, with another
  /// key.
  final String vaultId;
  final Uint8List key;
  final Random _random;

  static Uint8List newKey([Random? random]) => DiaryEnvelope.randomBytes(
    DiaryEnvelope.keyLength,
    random ?? Random.secure(),
  );

  /// A UUID, version 4.
  static String newVaultId([Random? random]) {
    final bytes = DiaryEnvelope.randomBytes(16, random ?? Random.secure());
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final digits = [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return [
      digits.substring(0, 8),
      digits.substring(8, 12),
      digits.substring(12, 16),
      digits.substring(16, 20),
      digits.substring(20),
    ].join('-');
  }

  final _ids = <DiaryDay, String>{};
  late final _hmac = Hmac(sha256, key);

  /// What the page of a day goes by in the account: the same on every phone,
  /// and telling nobody which day it is.
  String idOf(DiaryDay at) => _ids[at] ??= base64Url
      .encode(
        _hmac
            .convert(
              utf8.encode(
                'entry:${at.role.code}:${AppUtils.formatIsoDate(at.day)}',
              ),
            )
            .bytes,
      )
      .substring(0, 22);

  String _pageBond(String id) => 'duit-diary:v1:$vaultId:$id';

  String get _photoBond => 'duit-diary-photo:v1:$vaultId';

  Uint8List lockPage(DiaryPage page) => DiaryEnvelope.lock(
    utf8.encode(jsonEncode(page.value)),
    key: key,
    bond: _pageBond(idOf(page.at)),
    nonce: DiaryEnvelope.newNonce(_random),
  );

  /// The page that goes by [id]. Null where it does not open, or is nothing
  /// that this version of the app knows to be a page.
  DiaryPage? openPage(String id, Uint8List envelope) {
    final content = DiaryEnvelope.open(envelope, key: key, bond: _pageBond(id));
    if (content == null) return null;
    try {
      final page = DiaryPage.fromValue(jsonDecode(utf8.decode(content)));
      return page != null && idOf(page.at) == id ? page : null;
    } on FormatException {
      return null;
    }
  }

  Uint8List newPhotoNonce() => DiaryEnvelope.newNonce(_random);

  /// The same [nonce] gives the same envelope, so it need not be kept. Photos
  /// are heavy enough to be locked beside what is on the screen.
  Future<Uint8List> lockPhoto(Uint8List file, {required Uint8List nonce}) {
    final (key, bond) = (this.key, _photoBond);
    return Isolate.run(
      () => DiaryEnvelope.lock(file, key: key, bond: bond, nonce: nonce),
    );
  }

  Future<Uint8List?> openPhoto(Uint8List envelope) {
    final (key, bond) = (this.key, _photoBond);
    return Isolate.run(
      () => DiaryEnvelope.open(envelope, key: key, bond: bond),
    );
  }
}
