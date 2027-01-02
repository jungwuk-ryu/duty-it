import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/decor/own_look.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/pictures/private_pictures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';

const _stripe = DecorTape(patternCode: 'stripe', days: 1);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryStorage storage;
  late DutyStore store;
  late MemoryPictures files;
  late DecorBook book;
  var now = DateTime(2026, 12, 8, 12);

  Future<void> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    store = DutyStore(box: box)..onInit();
    book = DecorBook(
      store: store,
      pictures: PrivatePictures(files: files, line: FakePictureLine()),
      now: () => now,
    )..onInit();
  }

  setUp(() async {
    storage = MemoryStorage();
    files = MemoryPictures();
    now = DateTime(2026, 12, 8, 12);
    await open();
  });

  tearDown(() {
    book.onClose();
    store.onClose();
  });

  Decor decor() => book.decor.value;
  Map<String, String> items() => {
    for (final MapEntry(key: day, value: id) in decor().items.entries)
      '${day.month}/${day.day}': id,
  };
  Map<String, dynamic>? record(DutyCollection collection, String key) =>
      store.records.find(collection, key)?.value;

  test('has everything back after the app was closed', () async {
    book
      ..putItem(dutyDate('2026-12-10'), 'zz')
      ..putTape(dutyDate('2026-12-14'), _stripe.copyWith(days: 2, text: '둘이서'))
      ..setTitle(DateTime(2026, 12), const MonthTitle('12월 근무'))
      ..setPaper(PixelScene.snow)
      ..setAlwaysNight(true)
      ..setDDay(DDay(date: dutyDate('2026-12-29'), name: '강릉 여행'));
    final before = decor();
    await store.records.save();
    await open();
    expect(decor(), before);
    expect(items(), {'12/10': 'zz'});
    expect(decor().tapes.values.single.text, '둘이서');
    expect(decor().titleOf(DateTime(2026, 12))?.text, '12월 근무');
    expect(decor().paper, PixelScene.snow);
    expect(decor().isAlwaysNight, isTrue);
    expect(decor().dDay?.name, '강릉 여행');
  });

  test('remembers what is only this phone\'s business', () async {
    expect(book.scenesMove.value, isTrue);
    book.saveScenesMove(false);
    expect(book.takeAccountOffer(), isTrue);
    expect(book.takeAccountOffer(), isFalse);
    await pumpEventQueue();
    await open();
    expect(book.scenesMove.value, isFalse);
    expect(book.takeAccountOffer(), isFalse);
    // None of it is for the account, nor makes it a decorated calendar.
    expect(decor().isEmpty, isTrue);
    expect(store.records.valuesOf(DutyCollection.decorSettings), isEmpty);
  });

  test('writes only what the account takes', () {
    book.setPaper(PlainPaper.kraft);
    expect(record(DutyCollection.decorSettings, 'main'), {
      'handwriting': true,
      'paper': 'kraft',
    });
    book.putItem(dutyDate('2026-12-10'), 'heart');
    expect(record(DutyCollection.decorDays, '2026-12-10'), {
      'sticker': 'heart',
    });
    // Somebody's choice made elsewhere stays.
    store.edit(
      (records) => records.edit(DutyCollection.decorSettings, 'main', {
        'handwriting': false,
      }, initial: const {}),
    );
    book.setAlwaysNight(false);
    expect(
      record(DutyCollection.decorSettings, 'main')!['handwriting'],
      isFalse,
    );
  });

  test('takes back one change after another, and does them again', () {
    final day = dutyDate('2026-12-10');
    expect(book.canUndo, isFalse);
    book
      ..putItem(day, 'heart')
      ..putItem(day, 'star')
      ..putItem(day, null);
    expect(items(), isEmpty);
    book.undo();
    expect(items(), {'12/10': 'star'});
    book.undo();
    expect(items(), {'12/10': 'heart'});
    book.redo();
    expect(items(), {'12/10': 'star'});
    book
      ..undo()
      ..undo();
    expect(items(), isEmpty);
    expect(book.canUndo, isFalse);
    // Nothing is left behind of a day that had nothing.
    expect(record(DutyCollection.decorDays, '2026-12-10'), isNull);
    book.redo();
    expect(items(), {'12/10': 'heart'});
    book.putItem(day, 'cake');
    expect(book.canRedo, isFalse);
  });

  test('does not count what changes nothing', () {
    book
      ..putItem(dutyDate('2026-12-10'), 'heart')
      ..putItem(dutyDate('2026-12-10'), 'heart')
      ..putItem(dutyDate('2026-12-11'), null)
      ..putTape(dutyDate('2026-12-11'), null)
      ..setPaper(null)
      ..setDDay(null);
    book.undo();
    expect(book.canUndo, isFalse);
    expect(items(), isEmpty);
  });

  test('changes places where another day has an item already', () {
    book
      ..putItem(dutyDate('2026-12-10'), 'heart')
      ..putItem(dutyDate('2026-12-11'), 'star')
      ..moveItem(dutyDate('2026-12-10'), dutyDate('2026-12-11'));
    expect(items(), {'12/10': 'star', '12/11': 'heart'});
    book.moveItem(dutyDate('2026-12-11'), dutyDate('2026-12-20'));
    expect(items(), {'12/10': 'star', '12/20': 'heart'});
    // There is nothing to move from here.
    book.moveItem(dutyDate('2026-12-11'), dutyDate('2026-12-10'));
    expect(items(), {'12/10': 'star', '12/20': 'heart'});
    book
      ..undo()
      ..undo();
    expect(items(), {'12/10': 'heart', '12/11': 'star'});
  });

  test('leaves the item alone where a tape goes on or comes off', () {
    final day = dutyDate('2026-12-14');
    book
      ..putItem(day, 'heart')
      ..putTape(day, _stripe.copyWith(days: 3))
      ..putTape(day, null);
    expect(items(), {'12/14': 'heart'});
    expect(decor().tapes, isEmpty);
    book.undo();
    expect(decor().tapes[day]?.days, 3);
    book.undo();
    expect(items(), {'12/14': 'heart'});
  });

  test('never lets a tape run into the next one', () {
    book
      ..putTape(dutyDate('2026-12-17'), _stripe)
      ..putTape(dutyDate('2026-12-14'), _stripe.copyWith(days: 6));
    expect(decor().tapes[dutyDate('2026-12-14')]?.days, 3);
  });

  test('takes back what was written as one', () {
    final day = dutyDate('2026-12-14');
    for (final text in ['ㄷ', '두', '둘', '둘이', '둘이서']) {
      book.putTape(day, _stripe.copyWith(text: text), writing: true);
    }
    expect(decor().tapes[day]?.text, '둘이서');
    for (final text in ['1', '12', '12월']) {
      book.setTitle(DateTime(2026, 12), MonthTitle(text), writing: true);
    }
    book.undo();
    expect(decor().titles, isEmpty);
    expect(decor().tapes[day]?.text, '둘이서');
    book.undo();
    expect(decor().tapes, isEmpty);
  });

  test('takes back a whole month of ideas at once', () {
    book
      ..putItem(dutyDate('2026-12-01'), 'heart')
      ..putIdeas((
        items: {
          dutyDate('2026-12-10'): DecorItem.moon,
          dutyDate('2026-12-25'): DecorItem.gift,
        },
        tapes: {
          dutyDate('2026-12-10'): _stripe.copyWith(days: 3),
          dutyDate('2026-12-20'): _stripe,
        },
      ));
    expect(items(), {'12/1': 'heart', '12/10': 'zz', '12/25': 'gift'});
    expect(decor().tapes, hasLength(2));
    book.undo();
    expect(items(), {'12/1': 'heart'});
    expect(decor().tapes, isEmpty);
  });

  test('stops counting down, and takes that back', () {
    final day = DDay(date: dutyDate('2026-12-29'), name: '강릉 여행');
    book
      ..setDDay(day)
      ..setDDay(null);
    expect(decor().dDay, isNull);
    expect(record(DutyCollection.dDays, 'main'), isNull);
    book.undo();
    expect(decor().dDay, day);
  });

  test('goes back thirty steps', () {
    for (var i = 1; i <= 31; i++) {
      book.putItem(DateTime.utc(2026, 12, i), 'heart');
    }
    while (book.canUndo) {
      book.undo();
    }
    expect(items(), {'12/1': 'heart'});
  });

  test('is told of only when the calendar looks different', () {
    var told = 0;
    final worker = ever(book.decor, (_) => told++);
    store.setDuties({dutyDate('2026-12-10'): 'D'});
    expect(told, 0);
    book.putItem(dutyDate('2026-12-10'), 'heart');
    expect(told, 1);
    worker.dispose();
  });

  test('shows what came from another phone', () {
    store.edit(
      (records) => records.edit(DutyCollection.decorDays, '2026-12-24', {
        'sticker': 'tree',
      }, initial: const {}),
    );
    expect(items(), {'12/24': 'tree'});
    // It is not this phone's to take back.
    expect(book.canUndo, isFalse);
  });

  group('an item made of a photo', () {
    final cat = ownPicture(0x5A8C64);
    final day = dutyDate('2026-12-10');

    Future<String> make([String name = '고양이']) =>
        book.addItem(cat, name: name, look: OwnLook.soft);

    /// Waits for the pictures to come from the files.
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test('is there with its picture, and still is tomorrow', () async {
      final id = await make();
      expect(id, matches(RegExp(r'^my[A-Za-z0-9]{12}$')));
      expect(record(DutyCollection.myItems, id), {
        'name': '고양이',
        'look': 'so',
        'image': hashOf(cat),
        'madeAt': now.millisecondsSinceEpoch,
      });
      expect(decor().own[id]?.picture, isNotNull);
      // It stands nowhere yet, which leaves nothing to take back.
      expect(decor().items, isEmpty);
      expect(book.canUndo, isFalse);
      book.putItem(day, id);
      expect(decor().itemOn(day)?.name, '고양이');

      await store.records.save();
      await open();
      expect(files.kept, {hashOf(cat)});
      await settle();
      expect((decor().itemOn(day)! as OwnItem).picture, isNotNull);
    });

    test('comes in the order they were made', () async {
      final first = await make('하나');
      now = now.add(const Duration(minutes: 1));
      final second = await make('둘');
      expect(second, isNot(first));
      expect(decor().own.values.map((item) => item.name), ['둘', '하나']);
      // The same picture is kept once.
      expect(files.files, hasLength(1));
    });

    test('leaves the days it stood on', () async {
      final id = await make();
      final other = dutyDate('2026-12-11');
      book
        ..putItem(day, id)
        ..putTape(day, _stripe)
        ..putItem(other, 'heart')
        ..putItem(dutyDate('2026-12-20'), id);
      final item = decor().own[id]!;
      expect(book.daysWith(item), 2);
      expect(book.isOnlyHere(item), isFalse);
      book.deleteItem(item);
      expect(decor().own, isEmpty);
      expect(items(), {'12/11': 'heart'});
      expect(decor().tapes, hasLength(1));
      // Nothing names the picture any more.
      await store.records.save();
      await open();
      expect(files.files, isEmpty);
    });

    test('comes back with a step, and stands where it stood', () async {
      final id = await make();
      book
        ..putItem(day, id)
        ..putItem(dutyDate('2026-12-20'), id);
      final item = decor().own[id]!;
      book
        ..deleteItem(item)
        ..undo();
      expect(decor().own[id], item);
      expect(decor().own[id]!.picture, isNotNull);
      expect(items(), {'12/10': id, '12/20': id});
      book.redo();
      expect(decor().own, isEmpty);
      expect(items(), isEmpty);
    });

    test('leaves the D-day it stood beside', () async {
      final id = await make();
      book
        ..setDDay(DDay(date: dutyDate('2026-12-29'), sticker: id))
        ..deleteItem(decor().own[id]!);
      expect(decor().dDay, DDay(date: dutyDate('2026-12-29')));
      book.undo();
      expect(decor().dDay?.sticker, id);
    });

    test('does not once another one may have its place', () async {
      final id = await make();
      book
        ..putItem(day, 'heart')
        ..deleteItem(decor().own[id]!)
        ..putItem(day, 'kong');
      now = now.add(const Duration(minutes: 1));
      final next = await make('둘');
      // What was done since can still be taken back.
      book.undo();
      expect(items(), {'12/10': 'heart'});
      expect(book.canUndo, isFalse);
      expect(decor().own.keys, [next]);
    });

    test('goes where it is put among the others', () async {
      final ids = <String>[];
      for (final name in ['하나', '둘', '셋', '넷']) {
        ids.add(await make(name));
        now = now.add(const Duration(minutes: 1));
      }
      List<String> names() =>
          decor().own.values.map((item) => item.name).toList();
      expect(names(), ['넷', '셋', '둘', '하나']);
      final times = {for (final item in decor().own.values) item.madeAt};
      book.orderItems([ids[0], ids[3], ids[2], ids[1]]);
      expect(names(), ['하나', '넷', '셋', '둘']);
      expect({for (final item in decor().own.values) item.madeAt}, times);
      book.undo();
      expect(names(), ['넷', '셋', '둘', '하나']);
      expect(book.canUndo, isFalse);
      book.redo();
      expect(names(), ['하나', '넷', '셋', '둘']);
      // The next one is the first all the same, whatever the clock says.
      now = now.subtract(const Duration(hours: 1));
      await make('다섯');
      expect(names().first, '다섯');
      // One that went in the meantime is passed over.
      book
        ..deleteItem(decor().own[ids[2]]!)
        ..orderItems([ids[1], ids[2], ids[0], ids[3]]);
      expect(names().skip(1), ['둘', '하나', '넷']);
    });

    test('can be put in order where all are of one moment', () {
      const ids = ['myAAAAAAAA', 'myBBBBBBBB', 'myCCCCCCCC'];
      store.edit((records) {
        for (final id in ids) {
          records.create(DutyCollection.myItems, id, {
            'name': id,
            'image': 'aa',
            'madeAt': 5,
          });
        }
        return true;
      });
      expect(decor().own.keys, ids);
      for (final order in [ids.reversed.toList(), ids]) {
        book.orderItems(order);
        expect(decor().own.keys, order);
      }
    });

    test('is none without room for its picture', () async {
      files.isFull = true;
      await expectLater(make(), throwsStateError);
      expect(decor().own, isEmpty);
    });

    test('keeps the pictures where the records could not be read', () async {
      await make();
      await store.records.save();
      storage.isReadable = false;
      await open();
      expect(files.files, hasLength(1));
      expect(files.kept, isEmpty, reason: 'nobody asked again');
    });
  });

  group('the picture beside the day', () {
    final trip = DDay(date: dutyDate('2026-12-29'), name: '강릉 여행');
    final sea = ownPicture(0x3377CC);

    test('is put there and taken back like anything else', () async {
      book.setDDay(trip);
      await book.setDDayPicture(sea);
      expect(decor().dDay?.image, hashOf(sea));
      expect(decor().dDay?.picture, isNotNull);
      expect(record(DutyCollection.dDays, 'main'), {
        'date': '2026-12-29',
        'name': '강릉 여행',
        'image': hashOf(sea),
        'sticker': null,
      });
      book.undo();
      expect(decor().dDay, trip);
      book.redo();
      expect(decor().dDay?.picture, isNotNull);
      // A look at the name leaves it alone.
      book.setDDay(decor().dDay!.copyWith(name: '바다'), writing: true);
      expect(decor().dDay?.picture, isNotNull);
      book.setDDay(decor().dDay!.beside(sticker: 'bag'));
      expect(decor().dDay?.image, isNull);
      expect(decor().dDay?.picture, isNull);
      expect(record(DutyCollection.dDays, 'main'), {
        'date': '2026-12-29',
        'name': '바다',
        'image': null,
        'sticker': 'bag',
      });
      // A photo takes its place again.
      await book.setDDayPicture(sea);
      expect(decor().dDay?.sticker, isNull);
      expect(decor().dDay?.picture, isNotNull);
    });

    test('needs a day to be beside', () async {
      await book.setDDayPicture(sea);
      expect(decor().dDay, isNull);
      expect(book.canUndo, isFalse);
    });
  });
}
