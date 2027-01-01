import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:duty_it/app/core/diary/diary_cipher.dart';
import 'package:duty_it/app/core/diary/diary_envelope.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/locked_key.dart';
import 'package:duty_it/app/core/diary/recovery_code.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws 0, 1, 2 … 15 and then from the start: the salt and the nonce that the
/// server's rules give their examples for.
class _Counting implements Random {
  int _next = 0;

  @override
  int nextInt(int max) => _next++ % 16;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  double nextDouble() => throw UnimplementedError();
}

// The examples of the server's rules/duty-space.md. Its own tests keep them.
const _vaultId = '0f8fad5b-d9cb-469f-a165-70867728950e';
final _key = Uint8List.fromList([for (var i = 0; i < 32; i++) i]);
final _nonce = Uint8List.fromList([for (var i = 0; i < 12; i++) i]);
final _salt = Uint8List.fromList([for (var i = 0; i < 16; i++) i]);

const _body =
    'AQABAgMEBQYHCAkKCzwgpHSpgOAhrw/C2eKsWkGhsuZAlVllXgpX17MwWDKfMyaM0I21d+AA'
    'hkXPZDWDGALM3GfqUoGnRCwcyxPiVWEFwI61webrqA==';
const _byPassword =
    'AQABAgMEBQYHCAkKC6DLXo4Fz7enCFF9w4E/PSRg/TDVgwulrgQfRjdbVORM7GJ8akyV7Inb'
    '1uxbwA0aYw==';
const _byCode =
    'AQABAgMEBQYHCAkKC/4zim/jiFRR16Fs2pYumOH/THqG/BczaW2ElFtar0K2NAwN/Q25vDbR'
    'V+NWLrA8xQ==';

DiaryPage _page(Map<String, dynamic> value) => DiaryPage.fromValue(value)!;

final _firstNight = _page({
  'role': 'NURSE',
  'date': '2026-12-26',
  'text': '첫 야간',
});

String _hex(List<int> bytes) =>
    [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')].join();

void main() {
  DiaryCipher cipher({Random? random, String vaultId = _vaultId}) =>
      DiaryCipher(vaultId: vaultId, key: _key, random: random);

  group('as the server has it in its examples', () {
    test('a page goes by the same name', () {
      expect(cipher().idOf(_firstNight.at), 'l9oWQlStx03jsGD74ITxyg');
    });

    test('a page is locked the same way, and opens', () {
      final locked = cipher(random: _Counting()).lockPage(_firstNight);
      expect(base64Encode(locked), _body);
      expect(
        cipher().openPage('l9oWQlStx03jsGD74ITxyg', base64Decode(_body)),
        _firstNight,
      );
    });

    for (final (way, secret, made, wrapped) in [
      (
        DiarySecret.password,
        '봄날의 간호사 7',
        'bab3eba551d240905d6838105efee6029695802725846e3e89acaf4cc740972c',
        _byPassword,
      ),
      (
        DiarySecret.recovery,
        '0123456789ABCDEFGHJKMNPQ',
        'c8f57c4d0f876c3212b3da8d669bfe2a7ba1e3fb5c66d0793ba7d2b814518439',
        _byCode,
      ),
    ]) {
      test(
        'the key is locked the same way by ${way.name}, and opens',
        () async {
          final derived = await LockedKey.derive(
            secret,
            salt: _salt,
            memoryKib: 65536,
            iterations: 3,
            parallelism: 1,
          );
          expect(_hex(derived), made);

          final locked = await LockedKey.lock(
            _key,
            vaultId: _vaultId,
            way: way,
            secret: secret,
            random: _Counting(),
          );
          expect(locked.toValue(), {
            'salt': base64Encode(_salt),
            'memoryKib': 65536,
            'iterations': 3,
            'parallelism': 1,
            'wrappedKey': wrapped,
          });

          final received = LockedKey.fromValue(
            jsonDecode(jsonEncode(locked.toValue())) as Map<String, dynamic>,
          );
          expect(
            await received.open(vaultId: _vaultId, way: way, secret: secret),
            _key,
          );
        },
      );
    }
  });

  // As easy as the server allows, for the tests to be quick.
  Future<Uint8List?> openEasily(
    LockedKey locked, {
    String vaultId = _vaultId,
    DiarySecret way = DiarySecret.password,
    String secret = 'right',
  }) => locked.open(vaultId: vaultId, way: way, secret: secret);

  test('a wrong secret, another way or another diary opens nothing', () async {
    final locked = LockedKey(
      salt: _salt,
      memoryKib: 64,
      iterations: 1,
      parallelism: 1,
      wrapped: DiaryEnvelope.lock(
        _key,
        key: await LockedKey.derive(
          'right',
          salt: _salt,
          memoryKib: 64,
          iterations: 1,
          parallelism: 1,
        ),
        bond: 'duit-diary-key:v1:$_vaultId:password',
        nonce: _nonce,
      ),
    );
    expect(await openEasily(locked), _key);
    expect(await openEasily(locked, secret: 'right '), isNull);
    expect(await openEasily(locked, way: DiarySecret.recovery), isNull);
    expect(await openEasily(locked, vaultId: 'another'), isNull);
  });

  test('no page is locked twice the same way', () {
    final it = cipher();
    expect(it.lockPage(_firstNight), isNot(it.lockPage(_firstNight)));
  });

  test('a page opens only in its own place, and whole', () {
    final it = cipher();
    final id = it.idOf(_firstNight.at);
    final locked = it.lockPage(_firstNight);
    expect(it.openPage(id, locked), _firstNight);

    final other = it.idOf((role: DiaryRole.nurse, day: DateTime.utc(2026)));
    expect(it.openPage(other, locked), isNull);
    expect(cipher(vaultId: 'another').openPage(id, locked), isNull);
    for (final at in [0, 1, 13, locked.length - 1]) {
      final changed = Uint8List.fromList(locked)..[at] ^= 1;
      expect(it.openPage(id, changed), isNull, reason: 'byte $at');
    }
    expect(it.openPage(id, Uint8List(0)), isNull);
    expect(it.openPage(id, Uint8List.sublistView(locked, 0, 28)), isNull);
  });

  test('what is no page of this version stays closed', () {
    final it = cipher();
    final id = it.idOf(_firstNight.at);
    Uint8List locked(String content) => DiaryEnvelope.lock(
      utf8.encode(content),
      key: _key,
      bond: 'duit-diary:v1:$_vaultId:$id',
      nonce: _nonce,
    );
    expect(it.openPage(id, locked('[]')), isNull);
    expect(it.openPage(id, locked('{')), isNull);
    expect(it.openPage(id, locked('{"role":"NURSE"}')), isNull);
    // Locked under the name of another day.
    expect(
      it.openPage(id, locked('{"role":"NURSE","date":"2026-12-27"}')),
      isNull,
    );
  });

  test('a photo is the same envelope each time, and opens', () async {
    final it = cipher();
    final file = Uint8List.fromList([for (var i = 0; i < 999; i++) i % 251]);
    final nonce = it.newPhotoNonce();
    final locked = await it.lockPhoto(file, nonce: nonce);
    expect(locked, hasLength(file.length + DiaryEnvelope.overhead));
    expect(DiaryEnvelope.nonceOf(locked), nonce);
    expect(await it.openPhoto(locked), file);
    expect(
      sha256.convert(await cipher().lockPhoto(file, nonce: nonce)),
      sha256.convert(locked),
    );
    expect(await cipher(vaultId: 'another').openPhoto(locked), isNull);
  });

  test('each diary has a name and a key of its own', () {
    final names = {for (var i = 0; i < 50; i++) DiaryCipher.newVaultId()};
    expect(names, hasLength(50));
    final uuid = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    expect(names, everyElement(matches(uuid)));
    expect(DiaryCipher.newKey(), hasLength(32));
    expect(DiaryCipher.newKey(), isNot(DiaryCipher.newKey()));
  });

  test('a recovery code can be typed the way it is read', () {
    final code = RecoveryCode.make();
    expect(code, matches('^[0-9A-HJKMNP-TV-Z]{24}\$'));
    expect(RecoveryCode.make(), isNot(code));
    expect(RecoveryCode.groupsOf(code), hasLength(6));
    expect(RecoveryCode.groupsOf(code).join(), code);
    expect(RecoveryCode.groupsOf('ABCDE'), ['ABCD', 'E']);
    expect(
      RecoveryCode.tidy(' ${RecoveryCode.groupsOf(code).join(' - ')}\n'),
      code,
    );
    expect(RecoveryCode.tidy('oOiIlL 9b'), '0011119B');
  });
}
