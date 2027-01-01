import 'dart:math';

import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';

import 'diary_keys.dart';
import 'diary_phone.dart';
import 'fake_diary_server.dart';

/// What opens the diary of [turnedOn].
const vaultPassword = 'river-cloud-lamp-tiger';
const vaultCode = '7K3Q9XPM2FTAHB4W6ZRCN8DE';

/// An account whose diary an iPad turned on, with a page for each of [days].
Future<(FakeDiaryServer, DiaryPhone)> turnedOn(List<int> days) async {
  final random = Random(5);
  final cipher = DiaryCipher(
    vaultId: DiaryCipher.newVaultId(random),
    key: DiaryCipher.newKey(random),
    random: random,
  );
  Future<Object> lock(DiarySecret way, String secret) async =>
      (await QuickLocker().lock(
        cipher.key,
        vaultId: cipher.vaultId,
        way: way,
        secret: secret,
      )).toValue();
  final server = FakeDiaryServer(hashOf: DiaryPhotos.hashOf)
    ..vault = {
      'vaultId': cipher.vaultId,
      'passwordKey': await lock(DiarySecret.password, vaultPassword),
      'recoveryKey': await lock(DiarySecret.recovery, vaultCode),
    };
  final pad = await DiaryPhone.open(server, device: 2, cipher: cipher);
  for (final day in days) {
    pad.write((
      role: DiaryRole.nurse,
      day: DateTime.utc(2026, 12, day),
    ), '아이패드에서 쓴 $day일');
  }
  await pad.sync();
  return (server, pad);
}
