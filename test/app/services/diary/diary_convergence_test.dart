import 'dart:math';

import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/vault_line.dart';
import '../../../helpers/diary_phone.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/fake_diary_server.dart';
import '../../../helpers/own_pictures.dart';

/// Three phones write and erase whenever they like, lose requests and answers,
/// are closed in between, and write on while they wait. In the end all have
/// the same, and nothing that was written is missing. The same as the server's
/// `DiaryConvergenceTest`, with this app's own code.
class _Owner {
  _Owner(this._random);

  final Random _random;
  late final FakeDiaryServer server;
  late final List<DiaryPhone> phones;

  static final days = [
    for (var day = 1; day <= 4; day++)
      (role: DiaryRole.nurse, day: dutyDate('2026-12-0$day')),
  ];

  /// Every line, by the page it was written on. No two are the same.
  final _written = <String, DiaryDay>{};

  /// The lines that somebody saw and took out, on whichever phone.
  final _erased = <String>{};

  static Future<_Owner> start(int seed) async {
    final owner = _Owner(Random(seed));
    final (server, cipher) = DiaryPhone.account(seed: seed);
    owner
      ..server = server
      ..phones = [
        for (var device = 1; device <= 3; device++)
          await DiaryPhone.open(
            server,
            device: device,
            cipher: cipher,
            // So few that they go in parts.
            mostPages: 2,
          ),
      ];
    return owner;
  }

  T _any<T>(List<T> list) => list[_random.nextInt(list.length)];

  Future<void> doSomething() async {
    final phone = _any(phones);
    switch (_random.nextInt(21)) {
      case <= 8:
        _write(phone);
      case 9:
        _eraseLine(phone);
      case 10:
        _erasePage(phone);
      case <= 15:
        await phone.sync();
      case 16:
        await _syncBadly(phone, Travel.losesRequest);
      case 17 || 18:
        await _syncBadly(phone, Travel.losesAnswer);
      case 19:
        phone.line.whileWaiting = () {
          if (_random.nextInt(3) == 0) _write(phone);
        };
        await phone.sync();
        phone.line.whileWaiting = null;
      default:
        await phone.restart();
    }
  }

  Future<void> _syncBadly(DiaryPhone phone, Travel trouble) async {
    phone.line.travel = () => _any([Travel.arrives, trouble]);
    await phone.sync();
    phone.line.travel = () => Travel.arrives;
  }

  void _write(DiaryPhone phone) {
    final at = _any(days);
    final line = '${_written.length}번째 글';
    _written[line] = at;
    final lines = [...phone.linesOf(at)];
    phone.write(
      at,
      (lines..insert(_random.nextInt(lines.length + 1), line)).join('\n'),
    );
  }

  void _eraseLine(DiaryPhone phone) {
    if (phone.diary.isEmpty) return;
    final at = _any([...phone.diary.keys]);
    final lines = [...phone.linesOf(at)];
    final line = _any(lines);
    _erased.add(line);
    lines.remove(line);
    phone.write(at, lines.isEmpty ? null : lines.join('\n'));
  }

  void _erasePage(DiaryPhone phone) {
    if (phone.diary.isEmpty) return;
    final at = _any([...phone.diary.keys]);
    _erased.addAll(phone.linesOf(at));
    phone.write(at, null);
  }

  Future<void> expectNothingLost() async {
    for (var round = 0; round < 2; round++) {
      for (final phone in phones) {
        expect(await phone.sync(), isNull);
      }
    }
    final another = await DiaryPhone.open(
      server,
      device: 9,
      cipher: phones.first.cipher,
    );
    expect(await another.sync(), isNull);
    for (final phone in phones) {
      expect(phone.diary, another.diary);
      expect(phone.engine.unsent, isEmpty);
    }
    final missing = [
      for (final MapEntry(key: line, value: at) in _written.entries)
        if (!_erased.contains(line) && !another.linesOf(at).contains(line))
          line,
    ];
    expect(missing, isEmpty);
    // Whether texts were put together at all.
    expect(phones.expand((phone) => phone.met), isNotEmpty);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const steps = 150;

  for (var seed = 1; seed <= 12; seed++) {
    test(
      'nothing is lost and all become the same, in any order ($seed)',
      () async {
        final owner = await _Owner.start(seed);
        for (var i = 0; i < steps; i++) {
          await owner.doSomething();
        }
        await owner.expectNothingLost();
      },
    );
  }

  for (var seed = 21; seed <= 30; seed++) {
    test('what the server lost with a backup comes up again ($seed)', () async {
      final owner = await _Owner.start(seed);
      for (var i = 0; i < steps ~/ 3; i++) {
        await owner.doSomething();
      }
      final restore = owner.server.backUp();
      for (var i = 0; i < steps ~/ 3; i++) {
        await owner.doSomething();
      }
      restore();
      for (var i = 0; i < steps ~/ 3; i++) {
        await owner.doSomething();
      }
      await owner.expectNothingLost();
    });
  }

  test(
    'a version from before the second restoring wipes nothing out',
    () async {
      final owner = await _Owner.start(31);
      final [phone, tablet, _] = owner.phones;
      final at = _Owner.days.first;
      Future<void> both() async {
        await phone.sync();
        await tablet.sync();
      }

      phone.write(at, '백업 전');
      await both();
      final restore = owner.server.backUp();

      restore();
      phone.write(at, '${phone.textOf(at)}\n첫 번째 뒤 폰에서');
      await phone.sync();
      restore();
      tablet.write(at, '${tablet.textOf(at)}\n두 번째 뒤 태블릿에서');
      await tablet.sync();
      phone.write(at, '${phone.textOf(at)}\n이어서 폰에서');
      await both();
      await both();

      expect(
        phone.linesOf(at),
        unorderedEquals(['백업 전', '첫 번째 뒤 폰에서', '두 번째 뒤 태블릿에서', '이어서 폰에서']),
      );
      expect(tablet.linesOf(at), phone.linesOf(at));
    },
  );

  for (var seed = 41; seed <= 46; seed++) {
    test('photos come along to every phone ($seed)', () async {
      final random = Random(seed);
      final (server, cipher) = DiaryPhone.account(seed: seed);
      final phones = [
        for (var device = 1; device <= 2; device++)
          await DiaryPhone.open(server, device: device, cipher: cipher),
      ];
      final photos = [
        for (final color in [0x3366aa, 0xaa3366, 0x66aa33, 0xffcc00, 0x111111])
          ownPicture(color, width: 16, height: 16),
      ];
      for (var i = 0; i < 60; i++) {
        final phone = phones[random.nextInt(2)];
        final at = _Owner.days[random.nextInt(4)];
        switch (random.nextInt(8)) {
          case <= 2:
            await phone.putPhoto(at, photos[random.nextInt(photos.length)]);
          case 3:
            phone.book.edit(at, {DiaryPage.photoField: null});
          case 4:
            phone.write(at, '$i');
          case 5:
            // The account drops photos that no page has had for a while, and
            // the whole of it comes from a backup now and then.
            final onPages = {
              for (final page in phones.expand(
                (it) => it.book.pages.value.values,
              ))
                phone.ledger.photoOf(page.photo ?? '')?.envelope,
            };
            server.photos.removeWhere((hash, _) => !onPages.contains(hash));
          default:
            phone.line.travel = () =>
                Travel.values[random.nextInt(9) ~/ 7 * random.nextInt(3)];
            await phone.sync();
            phone.line.travel = () => Travel.arrives;
        }
      }
      for (var round = 0; round < 3; round++) {
        for (final phone in phones) {
          expect(await phone.sync(), isNull);
          for (final at in [...phone.book.otherPhotos.value.keys]) {
            phone.book.choosePhoto(at, takesOther: random.nextBool());
          }
        }
      }
      final [phone, tablet] = phones;
      expect(tablet.diary, phone.diary);
      for (final each in phones) {
        expect(each.engine.unsent, isEmpty);
        for (final page in each.book.pages.value.values) {
          if (page.photo case final hash?) {
            expect(each.files.files.keys, contains(hash));
          }
        }
      }
    });
  }
}
