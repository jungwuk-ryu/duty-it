import 'package:device_calendar_plus/device_calendar_plus.dart' as dcp;
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(closeDutySpace);

  DateTime day(int day) => DateTime.utc(2026, 12, day);

  group('painting', () {
    test('puts a duty on a day, and the same one takes it back off', () async {
      final duty = await DutySpaceFixture.open();
      final space = duty.space..startPainting(brush: 'N');
      space.paintDay(day(3));
      expect(duty.dutyOn('2026-12-03'), 'N');
      space.paintDay(day(3));
      expect(duty.dutyOn('2026-12-03'), isNull);
      // Another one goes over it.
      space.paintDay(day(3));
      space.brush.value = 'E';
      space.paintDay(day(3));
      expect(duty.dutyOn('2026-12-03'), 'E');
    });

    test('takes a whole stroke back at once', () async {
      final duty = await DutySpaceFixture.open(ids: 'D D D');
      final space = duty.space..startPainting(brush: 'O');
      for (final d in [2, 3, 4]) {
        space.sweepOver(day(d));
      }
      space.endStroke();
      space.paintDay(day(5));
      expect(duty.dutyOn('2026-12-04'), 'O');

      space.undo();
      expect(duty.dutyOn('2026-12-05'), isNull);
      expect(duty.dutyOn('2026-12-04'), 'O');
      space.undo();
      expect(
        [for (var d = 1; d <= 4; d++) duty.dutyOn('2026-12-0$d')],
        ['D', 'D', 'D', null],
      );
      expect(space.canUndo, isFalse);
      space.undo();
      expect(duty.dutyOn('2026-12-01'), 'D');
    });

    test('goes back with the finger that goes back', () async {
      final duty = await DutySpaceFixture.open(ids: 'D E N O');
      final space = duty.space..startPainting(brush: 'E');
      List<String?> days() => [
        for (var d = 1; d <= 6; d++) duty.dutyOn('2026-12-0$d'),
      ];
      void sweep(List<int> over) {
        for (final d in over) {
          space.sweepOver(day(d));
        }
      }

      // Each day is as it was before, not merely empty.
      sweep([1, 2, 3, 4, 5, 6, 5, 4]);
      expect(days(), ['E', 'E', 'E', 'E', null, null]);
      sweep([3, 2]);
      expect(days(), ['E', 'E', 'N', 'O', null, null]);
      // And on again, from where the finger turned.
      sweep([3, 4]);
      expect(days(), ['E', 'E', 'E', 'E', null, null]);
      // A finger that is quick, or not quite on the line, skips a day.
      sweep([1]);
      expect(days(), ['E', 'E', 'N', 'O', null, null]);

      space.endStroke();
      expect(space.canUndo, isTrue);
      space.undo();
      expect(days(), ['D', 'E', 'N', 'O', null, null]);
    });

    test('nothing is left to take back of a stroke that went back', () async {
      final duty = await DutySpaceFixture.open(ids: 'D');
      final space = duty.space..startPainting(brush: 'D');
      for (final d in [1, 2, 3, 2, 1]) {
        space.sweepOver(day(d));
      }
      space.endStroke();
      expect(duty.dutyOn('2026-12-02'), isNull);
      expect(space.canUndo, isFalse);

      // The next stroke knows nothing of the way this one went.
      for (final d in [3, 2, 1]) {
        space.sweepOver(day(d));
      }
      space.endStroke();
      expect(duty.dutyOn('2026-12-03'), 'D');
      expect(duty.dutyOn('2026-12-02'), 'D');
    });

    test('what was rubbed out comes back with the finger', () async {
      final duty = await DutySpaceFixture.open(ids: 'D E N');
      final space = duty.space..startPainting();
      space.brush.value = null;
      for (final d in [1, 2, 3, 2]) {
        space.sweepOver(day(d));
      }
      space.endStroke();
      expect(
        [for (var d = 1; d <= 3; d++) duty.dutyOn('2026-12-0$d')],
        [null, null, 'N'],
      );
    });

    test('a stroke over what is there already is no stroke', () async {
      final duty = await DutySpaceFixture.open(ids: 'D D');
      final space = duty.space..startPainting(brush: 'D');
      space
        ..sweepOver(day(1))
        ..sweepOver(day(2))
        ..endStroke();
      expect(space.canUndo, isFalse);
    });

    test('rubs out', () async {
      final duty = await DutySpaceFixture.open(ids: 'D E');
      final space = duty.space..startPainting();
      space.brush.value = null;
      space
        ..sweepOver(day(1))
        ..sweepOver(day(2))
        ..sweepOver(day(3))
        ..endStroke();
      expect(duty.store.roster.value.days, isEmpty);
      space.undo();
      expect(duty.dutyOn('2026-12-02'), 'E');
    });

    test('forgets its strokes once it is over', () async {
      final duty = await DutySpaceFixture.open();
      final space = duty.space
        ..startPainting(brush: 'D')
        ..sweepOver(day(1));
      // The finger was still down.
      space.stopPainting();
      expect(space.isPainting.value, isFalse);
      expect(space.canUndo, isFalse);
      expect(duty.dutyOn('2026-12-01'), 'D');
      space
        ..startPainting()
        ..undo();
      expect(duty.dutyOn('2026-12-01'), 'D');
    });

    test('takes up another brush when its own is gone', () async {
      final duty = await DutySpaceFixture.open(
        types: const [
          DutyType(id: 'm1', letter: 'M', name: '미드', kind: DutyKind.day),
        ],
      );
      final space = duty.space..startPainting(brush: 'm1');
      expect(space.brush.value, 'm1');
      space.stopPainting();
      final mine = duty.store.roster.value.types['m1']!;
      duty.store.saveType(mine.archive(archived: true));
      space.startPainting();
      expect(space.brush.value, isNot('m1'));
      expect(
        duty.store.roster.value.usable.map((type) => type.id),
        contains(space.brush.value),
      );
    });
  });

  test('loads a month once for all that show it', () async {
    final duty = await DutySpaceFixture.open();
    final grid = duty.space.openMonth(day(1));
    final sheet = duty.space.openMonth(DateTime(2026, 12, 20));
    expect(identical(grid, sheet), isTrue);
    duty.space.closeMonth(grid);
    expect(identical(duty.space.openMonth(day(9)), sheet), isTrue);
    duty.space
      ..closeMonth(sheet)
      ..closeMonth(sheet);
    expect(identical(duty.space.openMonth(day(1)), sheet), isFalse);
  });

  test('tells the time by Korea’s clock', () async {
    final duty = await DutySpaceFixture.open(now: '2026-12-08 00:30');
    expect(duty.space.readNow(), dutyTime('2026-12-08 00:30'));
  });

  testWidgets('looks whether the phone’s calendar may be read', (tester) async {
    final duty = await DutySpaceFixture.open();
    duty.phoneCalendar.isAllowed = false;
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(duty.phoneCalendar.checks, 1);
    expect(duty.space.deviceCalendar.isOn, isFalse);
    // Allowed in the system settings meanwhile.
    duty.phoneCalendar.isAllowed = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(duty.space.deviceCalendar.isOn, isTrue);
  });

  test('a duty that is in the phone as well is there once', () async {
    const letters = 'DDEEOONNNOO';
    final duty = await DutySpaceFixture.open(ids: letters.split('').join(' '));
    duty.calendar.data = CalendarMonthData(
      deviceEvents: [
        ...phoneEventsOf(DateTime(2026, 12), letters, names: {'D': '데이'}),
        phoneEvent('치과', DateTime(2026, 12, 2), hours: '10:00-11:00'),
      ],
      settled: true,
    );
    final month = duty.space.openMonth(DateTime(2026, 12));
    await pumpEventQueue();
    expect(month.entries.map((entry) => entry.title), ['치과']);
    expect(month.entriesOn(day(1)), isEmpty);

    // It is something else than the roster says by now.
    duty.store.setDuties({day(1): 'E'});
    await pumpEventQueue();
    expect(month.entriesOn(day(1)).single.title, '데이');
    expect(month.entries, hasLength(2));
    duty.store.setDuties({day(1): 'D'});
    await pumpEventQueue();
    expect(month.entriesOn(day(1)), isEmpty);
    duty.space.closeMonth(month);
  });

  test('knows which of the phone’s events are not one’s own', () async {
    const letters = 'DDEEOONNOODDEEOODDNNOOEEDDOONNO';
    const theirs = 'EEDDDOONNNOODDDOOEEEOONNNOODDDO';
    final duty = await DutySpaceFixture.open(ids: letters.split('').join(' '));
    duty.phoneCalendar.calendars = const [
      dcp.Calendar(id: 'mine', name: '나', readOnly: false),
      dcp.Calendar(id: 'family', name: '가족', readOnly: false),
      dcp.Calendar(id: 'club', name: '야구', readOnly: true),
    ];
    final date = DateTime(2026, 12, 9);
    duty.calendar.data = CalendarMonthData(
      deviceEvents: [
        ...phoneEventsOf(DateTime(2026, 12), theirs, calendar: 'family'),
        phoneEvent('경기', date, hours: '18:30-21:00', calendar: 'club'),
        phoneEvent('치과', date, hours: '10:00-11:00'),
        phoneEvent('생일', date),
      ],
      settled: true,
    );
    final month = duty.space.openMonth(DateTime(2026, 12));
    await pumpEventQueue();
    expect(
      {
        for (final entry in month.entriesOn(day(9)))
          entry.title: entry.isForeign,
      },
      {'경기': true, 'N': true, '생일': true, '치과': false},
    );
    duty.space.closeMonth(month);
  });
}
