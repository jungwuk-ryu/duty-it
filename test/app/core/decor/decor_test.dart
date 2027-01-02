import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

DecorTape _tape(int days, [String text = '']) =>
    DecorTape(patternCode: 'stripe', days: days, text: text);

Decor _read({
  Map<String, Map<String, dynamic>> days = const {},
  Map<String, Map<String, dynamic>> own = const {},
  Map<String, Map<String, dynamic>> months = const {},
  Map<String, dynamic>? settings,
  Map<String, dynamic>? dDay,
}) => Decor.fromValues(
  days: days,
  own: own,
  months: months,
  settings: settings,
  dDay: dDay,
);

void main() {
  test('is read as the account has it', () {
    final decor = _read(
      days: {
        '2026-12-10': {'sticker': 'zz'},
        '2026-12-14': {
          'sticker': null,
          'tapePattern': 'starry',
          'tapeDays': 2,
          'tapeText': '둘이서',
        },
      },
      months: {
        '2026-12': {'title': '12월 근무', 'titlePattern': 'ribbon'},
        '2027-01': {'title': null, 'titlePattern': null},
      },
      settings: {'paper': 'pxsnow', 'paperLight': 'night', 'handwriting': true},
      dDay: {'date': '2026-12-29', 'name': '강릉 여행', 'image': null},
    );
    expect(decor.items, {dutyDate('2026-12-10'): 'zz'});
    expect(decor.tapes, {
      dutyDate('2026-12-14'): const DecorTape(
        patternCode: 'starry',
        days: 2,
        text: '둘이서',
      ),
    });
    expect(
      decor.titleOf(DateTime(2026, 12, 9)),
      const MonthTitle('12월 근무', pattern: TapePattern.ribbon),
    );
    expect(decor.titleOf(DateTime(2027)), isNull);
    expect(decor.paper, PixelScene.snow);
    expect(decor.isNight(isDark: false), isTrue);
    expect(decor.dDay, DDay(date: dutyDate('2026-12-29'), name: '강릉 여행'));
    expect(decor.isEmpty, isFalse);
  });

  test('has what was made of photos beside what comes with the app', () {
    final decor = _read(
      days: {
        '2026-12-10': {'sticker': 'zz'},
        '2026-12-11': {'sticker': 'myAAAAAAAAAA'},
        // Thrown away on another phone.
        '2026-12-12': {'sticker': 'myGONE'},
      },
      own: {
        'myAAAAAAAAAA': {
          'name': '고양이',
          'look': 'so',
          'image': 'aa',
          'madeAt': 100,
        },
        'myBBBBBBBBBB': {
          'name': '',
          'look': 'clay',
          'image': 'bb',
          'madeAt': 200,
        },
        'myCCCCCCCCCC': {'name': '빈 것', 'look': 'px', 'madeAt': 300},
      },
    );
    expect(decor.itemOn(dutyDate('2026-12-10')), DecorItem.moon);
    final cat = decor.itemOn(dutyDate('2026-12-11'))! as OwnItem;
    expect((cat.name, cat.look, cat.image), ('고양이', OwnLook.soft, 'aa'));
    expect(cat.picture, isNull);
    expect(decor.itemOn(dutyDate('2026-12-12')), isNull);
    expect(decor.itemOn(dutyDate('2026-12-13')), isNull);
    // The newest comes first, and one without a picture is none.
    expect(decor.own.keys, ['myBBBBBBBBBB', 'myAAAAAAAAAA']);
    expect(decor.itemsIn(DecorPack.own), decor.own.values);
    expect(decor.own['myBBBBBBBBBB']!.name, OwnItem.nameless);
    // A look of a later version is shown as it is.
    expect(decor.own['myBBBBBBBBBB']!.look, isNull);
    expect(cat.toValue(), {
      'name': '고양이',
      'look': 'so',
      'image': 'aa',
      'madeAt': 100,
    });
  });

  test('is not decorated yet with an item that stands nowhere', () {
    final decor = _read(
      own: {
        'myAAAAAAAAAA': {'name': '고양이', 'image': 'aa', 'madeAt': 100},
      },
    );
    expect(decor.isEmpty, isTrue);
    expect(decor, isNot(_read()));
  });

  test('takes what it does not know for nothing, and keeps its name', () {
    final decor = _read(
      days: {
        '2026-12-10': {'sticker': 'spaceship'},
        '2026-12-14': {'tapePattern': 'lace', 'tapeDays': 1},
        '2026-12-15': {'tapePattern': 'dot'},
      },
      settings: {'paper': 'marble', 'paperLight': 'dusk'},
      dDay: const {},
    );
    expect(decor.items.values, ['spaceship']);
    expect(decor.tapes.values.single.pattern, isNull);
    expect(decor.tapes.values.single.patternCode, 'lace');
    expect(decor.paper, isNull);
    expect(decor.paperCode, 'marble');
    expect(decor.isNight(isDark: true), isTrue);
    expect(decor.isNight(isDark: false), isFalse);
    expect(decor.dDay, isNull);
  });

  test('is plain with nothing but a day to count down to', () {
    expect(const Decor().isEmpty, isTrue);
    final counted = Decor(dDay: DDay(date: dutyDate('2026-12-29')));
    expect(counted.isEmpty, isTrue);
    expect(
      Decor(
        dDay: DDay(date: dutyDate('2026-12-29'), image: 'a' * 64),
      ).isEmpty,
      isFalse,
    );
    expect(
      Decor(
        dDay: DDay(date: dutyDate('2026-12-29'), sticker: 'bag'),
      ).isEmpty,
      isFalse,
    );
  });

  test('has a photo or an item beside the day, never both', () {
    DDay? read(Map<String, dynamic> beside) =>
        _read(dDay: {'date': '2026-12-29', 'name': '강릉 여행', ...beside}).dDay;
    expect(read({'sticker': 'bag'})?.sticker, 'bag');
    final both = read({'sticker': 'bag', 'image': 'a' * 64})!;
    expect((both.image, both.sticker), ('a' * 64, null));
    final trip = read({'sticker': 'bag'})!;
    expect(trip.copyWith(name: '바다').sticker, 'bag');
    expect(trip.beside(image: 'b' * 64).sticker, isNull);
    expect(trip.beside().sticker, isNull);
    expect(both.beside(sticker: 'kong').image, isNull);
    expect(Decor.dDayValue(trip)['sticker'], 'bag');
  });

  test('gives each month its own scene where that is chosen', () {
    final decor = _read(settings: {'paper': 'pxall'});
    expect(decor.sceneOf(DateTime(2027)), PixelScene.spa);
    expect(decor.sceneOf(DateTime(2026, 12)), PixelScene.snow);
    expect(_read(settings: {'paper': 'kraft'}).sceneOf(DateTime(2027)), isNull);
  });

  group('a bag of stickers', () {
    final today = DateTime(2027, 1, 2);

    test('has the season and the usual ones in it', () {
      final decor = _read(settings: {'paper': 'bag'});
      expect(decor.bag, StickerBag.mixed);
      expect(decor.hasGround(DateTime(2027)), isTrue);
      final goods = decor.goodsOf(StickerBag.mixed, today: today);
      expect(goods.toSet(), hasLength(goods.length));
      // Of both, whatever there is room for.
      expect(
        {for (final item in goods.take(8)) (item as PackItem).pack},
        {DecorPack.winter, DecorPack.basic},
      );
      expect(
        decor.goodsOf(StickerBag.mixed, today: DateTime(2027, 7)),
        containsAll(DecorItem.of(DecorPack.summer)),
      );
    });

    test('or those of one pack alone', () {
      for (final bag in StickerBag.values) {
        if (bag.pack case final pack? when pack != DecorPack.own) {
          expect(
            _read().goodsOf(bag, today: today),
            DecorItem.of(pack),
            reason: bag.code,
          );
        }
      }
    });

    test('has the others in it while there are none of one\'s own', () {
      final decor = _read(settings: {'paper': 'bagown'});
      expect(decor.paper, StickerBag.own);
      expect(decor.hasLooseOwn, isFalse);
      expect(decor.bag, StickerBag.mixed);
      expect(_read(settings: {'paper': 'grid'}).bag, isNull);
    });
  });

  group('a tape', () {
    test('stays in its week and in its month', () {
      // A Monday, a Saturday, and the last Thursday of the year.
      expect(Decor.longestFrom(dutyDate('2026-12-14')), 6);
      expect(Decor.longestFrom(dutyDate('2026-12-12')), 1);
      expect(Decor.longestFrom(dutyDate('2026-12-13')), 7);
      expect(Decor.longestFrom(dutyDate('2026-12-31')), 1);
      final decor = _read(
        days: {
          '2026-12-18': {'tapePattern': 'dot', 'tapeDays': 7},
        },
      );
      expect(decor.tapes.values.single.days, 2);
    });

    test('is found on every day it runs over', () {
      final decor = Decor(tapes: {dutyDate('2026-12-14'): _tape(3)});
      expect(decor.tapeOver(dutyDate('2026-12-13')), isNull);
      for (final day in ['2026-12-14', '2026-12-15', '2026-12-16']) {
        expect(decor.tapeOver(dutyDate(day))?.start, dutyDate('2026-12-14'));
      }
      expect(decor.tapeOver(dutyDate('2026-12-17')), isNull);
      expect(
        Decor.lastDayOf(decor.tapeOver(dutyDate('2026-12-15'))!),
        dutyDate('2026-12-16'),
      );
    });

    test('never runs into the next one', () {
      final decor = Decor(
        tapes: {
          dutyDate('2026-12-14'): _tape(1),
          dutyDate('2026-12-17'): _tape(2),
        },
      );
      expect(decor.roomFrom(dutyDate('2026-12-14')), 3);
      expect(decor.roomFrom(dutyDate('2026-12-17')), 3);
      expect(decor.roomFrom(dutyDate('2026-12-19')), 1);
    });
  });

  test('is written in just the fields the account has', () {
    expect({
      'sticker',
      ...Decor.tapeValue(_tape(2, '쉼')).keys,
    }, DutyCollection.decorDays.fields.toSet());
    expect(Decor.tapeValue(_tape(2, '쉼')), {
      'tapePattern': 'stripe',
      'tapeDays': 2,
      'tapeText': '쉼',
    });
    expect(Decor.tapeValue(null).values, everyElement(isNull));
    expect(
      Decor.titleValue(const MonthTitle('12월')).keys,
      DutyCollection.decorMonths.fields,
    );
    expect(Decor.dDayValue(DDay(date: dutyDate('2026-12-29'))), {
      'date': '2026-12-29',
      'name': null,
      'image': null,
      'sticker': null,
    });
    expect(Decor.lightValue(true), 'night');
    expect(Decor.lightValue(false), 'day');
    expect(Decor.lightValue(null), isNull);
  });
}
