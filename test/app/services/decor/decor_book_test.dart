import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/decor/decor_book.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/memory_box.dart';

const _stripe = DecorTape(patternCode: 'stripe', days: 1);

void main() {
  late MemoryStorage storage;
  late DutyStore store;
  late DecorBook book;

  Future<void> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    store = DutyStore(box: box)..onInit();
    book = DecorBook(store: store)..onInit();
  }

  setUp(() async {
    storage = MemoryStorage();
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
}
