import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DutyType type(String id) => DutyType.builtInById[id]!;

  test('a duty ending before it starts runs into the next day', () {
    expect(type('D').length, 8 * 60);
    expect(type('D').endsNextDay, isFalse);
    expect(type('N').length, 8 * 60);
    expect(type('N').endsNextDay, isTrue);
    expect(type('O').length, 0);
  });

  test('counts the hours between ten at night and six in the morning', () {
    expect(type('D').nightMinutes, 0);
    expect(type('E').nightMinutes, 60);
    expect(type('N').nightMinutes, 7 * 60);
    // From 06:45 there is nothing left of the night, from 05:00 an hour.
    expect(DutyType.nightOverlap(6 * 60 + 45, 19 * 60), 0);
    expect(DutyType.nightOverlap(5 * 60, 13 * 60), 60);
    // Called in at 23:30 and home at 03:00 the next day.
    expect(DutyType.nightOverlap(23 * 60 + 30, 27 * 60), 3 * 60 + 30);
    // Two whole nights.
    expect(DutyType.nightOverlap(18 * 60, 56 * 60), 16 * 60);
  });

  test('comes back from what was saved as it was', () {
    for (final type in DutyType.builtIn) {
      expect(DutyType.fromValue(type.id, type.toValue()), type);
    }
  });

  test('odd or unknown values never throw', () {
    final type = DutyType.fromValue('x1', {
      'letter': 3,
      'name': null,
      'kind': 'SOMETHING_NEW',
      'startMinute': '7',
      'leaveQuarters': 1.5,
    });
    expect(type.kind, DutyKind.unknown);
    expect(type.letter, '');
    expect(type.hasTimes, isFalse);
    expect(type.leaveQuarters, 0);
  });

  test('lists work first, then days off, leaves and standbys', () {
    const mid = DutyType(
      id: 'm1',
      letter: 'M',
      name: '중간 근무',
      kind: DutyKind.day,
      sortOrder: 1,
    );
    const standby = DutyType(
      id: 'c1',
      letter: '콜',
      name: '콜 대기',
      kind: DutyKind.call,
    );
    final sorted = [standby, ...DutyType.builtIn.reversed, mid]
      ..sort(DutyType.compare);
    expect(
      [for (final type in sorted) type.id],
      ['D', 'm1', 'E', 'N', 'T', 'O', 'em', 'V', 'hf', 'sl', 'sk', 'c1'],
    );
  });

  group('a day', () {
    test('comes back from what was saved as it was', () {
      const day = DutyDay(
        typeId: 'D',
        overtimeMinutes: 0,
        mealSkipped: true,
        callOuts: [(start: 1290, end: 1500)],
      );
      expect(DutyDay.fromValue(day.toValue()), day);
      expect(day.isEmpty, isFalse);
    });

    test('is empty with nothing but default values', () {
      expect(DutyDay.fromValue(const {}).isEmpty, isTrue);
      expect(DutyDay.fromValue(DutyDay.empty.toValue()).isEmpty, isTrue);
      // Having left on time is something that was written down.
      expect(const DutyDay(overtimeMinutes: 0).isEmpty, isFalse);
    });

    test('leaves out a time called in that makes no sense', () {
      final day = DutyDay.fromValue({
        'typeId': 5,
        'callOuts': [
          {'startMinute': 100, 'endMinute': 90},
          {'startMinute': 100},
          'soon',
          {'startMinute': 100, 'endMinute': 160},
        ],
      });
      expect(day.typeId, isNull);
      expect(day.callOuts, [(start: 100, end: 160)]);
    });
  });
}
