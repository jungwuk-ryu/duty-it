import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/decor_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/memory_box.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => LocalBox.storageFactory = (_) => MemoryStorage());
  tearDown(closeDutySpace);

  DateTime day(int of) => DateTime.utc(2026, 12, of);

  group('the mode', () {
    test('is offered once it is known whose calendar it is', () async {
      final duty = await openDecorated(role: null);
      expect(duty.decor.isOffered, isFalse);
      expect(duty.decor.isShown, isFalse);
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
      expect(duty.decor.isOffered, isTrue);
      expect(duty.decor.isShown, isTrue);
    });

    test('and painting end each other', () async {
      final duty = await openDecorated();
      duty.space.startPainting();
      expect(duty.decor.isShown, isFalse);
      duty.decor.start(day: day(10));
      expect(duty.space.isPainting.value, isFalse);
      expect(duty.decor.isShown, isTrue);
      expect(duty.decor.day, day(10));
      duty.space.startPainting();
      await Future<void>.delayed(Duration.zero);
      expect(duty.decor.isOn.value, isFalse);
    });

    test('takes the clean view and the day before with it', () async {
      final duty = await openDecorated();
      duty.decor.isClean.value = true;
      expect(duty.decor.isShown, isFalse);
      duty.decor.start(day: day(10));
      expect(duty.decor.isClean.value, isFalse);
      duty.decor.stop();
      expect(duty.decor.isShown, isTrue);
    });

    test('begins and ends with nothing to undo', () async {
      final duty = await openDecorated();
      expect(duty.decorBook.canUndo, isTrue);
      duty.decor.start(day: day(12));
      expect(duty.decorBook.canUndo, isFalse);
      duty.decor.putItem(DecorItem.heart);
      expect(duty.decorBook.canUndo, isTrue);
      duty.decor.stop();
      expect(duty.decorBook.canUndo, isFalse);
      expect(duty.decor.itemOn(day(12)), DecorItem.heart);
    });
  });

  testWidgets('a friend\'s days beside mine hide it, until it is worked on', (
    tester,
  ) async {
    final space = await FriendSpace.open();
    final DutySpaceFixture(:decor, :decorBook) = space.duty;
    decorBook.putItem(day(8), 'kong');
    expect(decor.isShown, isTrue);
    space.service.layBeside(space.numbers['박지우']);
    expect(decor.isShown, isFalse);
    decor.start(day: day(8));
    expect(space.service.beside, isNull);
    expect(decor.isShown, isTrue);
    await closeFriends(tester);
  });

  group('an item', () {
    test('goes when it is chosen again', () async {
      final DutySpaceFixture(:decor) = await openDecorated();
      decor.start(day: day(10));
      expect(decor.item, DecorItem.kong);
      decor.putItem(DecorItem.star);
      expect(decor.item, DecorItem.star);
      decor.putItem(DecorItem.star);
      expect(decor.item, isNull);
    });

    test('is followed to where it goes', () async {
      final DutySpaceFixture(:decor) = await openDecorated();
      decor
        ..start(day: day(10))
        ..moveItem(day(10), day(11));
      expect(decor.day, day(11));
      expect(decor.itemOn(day(10)), isNull);
      expect(decor.item, DecorItem.kong);
    });

    test('stays where it is from one day to the next', () async {
      final DutySpaceFixture(:decor) = await openDecorated();
      decor
        ..start(day: day(10))
        ..step(1);
      expect(decor.day, day(11));
      expect(decor.item, isNull);
      expect(decor.itemOn(day(10)), DecorItem.kong);
      decor
        ..step(-1)
        ..step(-1);
      expect(decor.day, day(9));
      expect(decor.decor.items.keys, [day(10)]);
      expect(decor.book.canUndo, isFalse);
      // On into the next month.
      decor
        ..choose(day(31))
        ..step(1);
      expect(decor.day, DateTime.utc(2027));
      decor.step(-1);
      expect(decor.day, day(31));
    });

    test('lives with the duty of its day', () async {
      final DutySpaceFixture(:decor) = await openDecorated();
      expect(decor.poseOn(day(7)), ItemPose.night);
      expect(decor.poseOn(day(10)), ItemPose.sleep);
      expect(decor.poseOn(day(11)), ItemPose.free);
      expect(decor.poseOn(day(12)), ItemPose.day);
    });
  });

  test('all ideas for the month come at once, and say so', () async {
    final DutySpaceFixture(:decor) = await openDecorated(isBare: true);
    decor
      ..start(day: day(10))
      ..putIdeas();
    final put = decor.decor;
    expect(put.items, isNotEmpty);
    expect(put.tapes, isNotEmpty);
    expect(
      decor.headline().note,
      '스티커 ${put.items.length}개와 테이프 ${put.tapes.length}개를 붙였어요',
    );
    decor.putIdeas();
    expect(decor.headline().note, '더 붙일 추천이 없어요');
    // What came of it is said until something else is done.
    decor.choose(day(4));
    expect(decor.headline().note, '달력에서 날짜 누르기');
    expect(decor.headline(picksUp: true).note, '끌어서 날짜에 붙이기');
    decor
      ..undo()
      ..undo();
    expect(decor.decor.isEmpty, isTrue);
  });

  group('a tape', () {
    test('is as long as the duty goes on, and can be stretched', () async {
      final DutySpaceFixture(:decor) = await openDecorated(isBare: true);
      decor
        ..start(tool: DecorTool.tape, day: day(7))
        ..putTape(TapePattern.dot);
      expect(decor.tape?.tape.days, 3);
      expect(decor.headline().note, '물방울 테이프 3일');
      // From anywhere under it.
      decor.choose(day(9));
      expect(decor.tape?.start, day(7));
      decor.stretchTape(1);
      expect(decor.tape?.tape.days, 4);
      // To the end of the week at most.
      decor
        ..stretchTape(1)
        ..stretchTape(1);
      expect(decor.canStretchTape(1), isFalse);
      expect(decor.tape?.tape.days, 6);
      decor.putTape(TapePattern.check);
      expect(decor.tape?.tape.days, 6);
      decor.takeTapeOff();
      expect(decor.tape, isNull);
      expect(decor.headline().note, '테이프를 붙일 날');
    });

    test('is not needed for a note, which goes with its words', () async {
      final DutySpaceFixture(:decor) = await openDecorated(isBare: true);
      decor
        ..start(tool: DecorTool.text, day: day(14))
        ..writeOnDay('치과')
        ..writeOnDay('치과 2시');
      expect(decor.tape?.tape.text, '치과 2시');
      expect(decor.tape?.tape.isMemo, isTrue);
      decor.writeOnDay('');
      expect(decor.tape, isNull);
      decor.undo();
      expect(decor.tape, isNull);
    });

    test('keeps its place when its words go', () async {
      final DutySpaceFixture(:decor) = await openDecorated();
      decor
        ..start(tool: DecorTool.text, day: day(8))
        ..writeOnDay('');
      expect(decor.tape?.tape.days, 3);
      expect(decor.tape?.tape.text, '');
    });
  });

  test('a title keeps its pattern as it is written', () async {
    final DutySpaceFixture(:decor) = await openDecorated();
    decor
      ..start(tool: DecorTool.text)
      ..putTitlePattern(TapePattern.starry)
      ..writeTitle('끝자락');
    final title = decor.decor.titleOf(DateTime(2026, 12));
    expect(title?.text, '끝자락');
    expect(title?.pattern, TapePattern.starry);
    decor.writeTitle('');
    expect(decor.decor.titleOf(DateTime(2026, 12)), isNull);
  });

  group('the D-day', () {
    test('is called what there is on it', () async {
      final duty = await openDecorated(isBare: true);
      final decor = duty.decor..start(tool: DecorTool.dDay, day: day(10));
      expect(decor.headline(), (title: '디데이', note: '달력에서 셀 날 누르기'));
      decor.choose(day(25));
      expect(decor.dDay?.name, '성탄절');
      expect(decor.headline().title, '12월 25일 (금)');
      expect(decor.headline().note, startsWith('근무 '));
      // One without a name has its date.
      decor.choose(day(22));
      expect(decor.dDay?.name, '');
      expect(DecorController.nameOf(decor.dDay!), '12월 22일');
      decor.nameDDay('이사');
      expect(DecorController.nameOf(decor.dDay!), '이사');
      decor.stopCounting();
      expect(decor.dDay, isNull);
    });

    test('is called by the words of a long title that matter', () async {
      final duty = await openDecorated(isBare: true);
      duty.calendar.data = CalendarMonthData(
        settled: true,
        deviceEvents: [phoneEvent('2026 동계 간호 학술대회', DateTime(2026, 12, 17))],
      );
      final decor = duty.decor..start(tool: DecorTool.dDay, day: day(10));
      // A month is read once something is asked about it.
      expect(decor.picksFrom(), isEmpty);
      await pumpEventQueue();
      expect(decor.picksFrom(), [day(17)]);
      decor.pickDDay(day(17));
      expect(decor.dDay?.name, '동계 간호 학술대회');
    });

    test('has one thing beside it, on whatever day it is', () async {
      final duty = await openDecorated();
      final decor = duty.decor..putBesideDDay(DecorItem.bag);
      expect(decor.dDayItem, DecorItem.bag);
      decor.pickDDay(day(30));
      expect(decor.dDayItem, DecorItem.bag);
      decor.putBesideDDay(DecorItem.kong);
      expect(decor.dDayItem, DecorItem.kong);
      // Once more takes it away.
      decor.putBesideDDay(DecorItem.kong);
      expect(decor.dDayItem, isNull);
      decor
        ..putBesideDDay(DecorItem.kong)
        ..clearBesideDDay();
      expect(decor.dDayItem, isNull);
      decor
        ..stopCounting()
        ..putBesideDDay(DecorItem.kong);
      expect(decor.dDay, isNull);
    });

    test('is none that has gone by', () async {
      final duty = await openDecorated(isBare: true);
      final decor = duty.decor
        ..start(tool: DecorTool.dDay, day: day(10))
        ..choose(day(7));
      expect(decor.dDay, isNull);
      expect(decor.headline().note, '지난 날은 셀 수 없어요');
      decor.choose(day(9));
      expect(decor.dDay?.date, day(9));
      duty.now = dutyTime('2026-12-10 09:00');
      expect(decor.dDay, isNull);
    });
  });

  test('the papers start with the kind that lies there', () async {
    final DutySpaceFixture(:decor) = await openDecorated();
    decor.start(tool: DecorTool.paper);
    expect(decor.showsScenes, isTrue);
    decor.putPaper(PlainPaper.kraft);
    expect(decor.showsScenes, isFalse);
    decor.showsScenes = true;
    expect(decor.showsScenes, isTrue);
    // A tap on a day goes back to it.
    decor.choose(day(3));
    expect(decor.tool.value, DecorTool.item);
  });
}
