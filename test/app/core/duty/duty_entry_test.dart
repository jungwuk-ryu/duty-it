import 'package:duty_it/app/core/duty/duty_entry.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  const early = DutyType(
    id: 'early',
    letter: 'D1',
    name: '이른 데이',
    kind: DutyKind.day,
    startMinute: 6 * 60 + 30,
    endMinute: 15 * 60,
  );
  const standby = DutyType(
    id: 'call',
    letter: 'C',
    name: '당직 대기',
    kind: DutyKind.call,
    startMinute: 18 * 60,
    endMinute: 8 * 60,
  );
  final roster = dutyRoster(
    '2026-12-01',
    'D N O V early call ?? -',
    types: [early, standby],
  );
  List<DutyEntry?> entries(DutyEntryStyle style) => [
    for (var day = 1; day <= 8; day++)
      DutyEntry.of(roster, DateTime.utc(2026, 12, day), style),
  ];
  List<String?> titles(DutyEntryName naming) => [
    for (final entry in entries(DutyEntryStyle(naming: naming))) entry?.title,
  ];

  test('is called by its name, its letter or its hours', () {
    expect(titles(DutyEntryName.name), [
      '데이',
      '나이트',
      '오프',
      '연차',
      '이른 데이',
      '당직 대기',
      '?',
      null,
    ]);
    expect(titles(DutyEntryName.letter), [
      'D',
      'N',
      'O',
      '연',
      'D1',
      'C',
      '?',
      null,
    ]);
    expect(titles(DutyEntryName.hours), [
      '07–15',
      '23–07',
      '오프',
      '연차',
      '06:30–15:00',
      '18–08',
      '?',
      null,
    ]);
  });

  test('takes the whole day it starts on', () {
    final night = entries(const DutyEntryStyle())[1]!;
    expect(night.isAllDay, isTrue);
    expect(night.start, DateTime.utc(2026, 12, 2));
    expect(night.end, DateTime.utc(2026, 12, 3));
  });

  test('or runs from its start to its end, a night in one piece', () {
    final timed = entries(const DutyEntryStyle(isTimed: true));
    expect(timed[1]!.isAllDay, isFalse);
    expect(timed[1]!.start, DateTime.utc(2026, 12, 2, 23));
    expect(timed[1]!.end, DateTime.utc(2026, 12, 3, 7));
    expect(timed[5]!.start, DateTime.utc(2026, 12, 6, 18));
    expect(timed[5]!.end, DateTime.utc(2026, 12, 7, 8));
    // Nobody knows when these are.
    expect(
      [timed[2]!.isAllDay, timed[3]!.isAllDay, timed[6]!.isAllDay],
      [true, true, true],
    );
  });

  test('leaves out days off where nobody wants them', () {
    final shifts = entries(const DutyEntryStyle(includesDaysOff: false));
    expect([shifts[2], shifts[3]], [null, null]);
    expect(shifts.nonNulls, hasLength(5));
  });

  test('is written the way somebody chose the last time', () {
    for (final style in [
      const DutyEntryStyle(),
      const DutyEntryStyle(
        naming: DutyEntryName.hours,
        includesDaysOff: false,
        isTimed: true,
      ),
    ]) {
      expect(DutyEntryStyle.fromValue(style.toValue()), style);
    }
    expect(DutyEntryStyle.fromValue(const {}), const DutyEntryStyle());
    expect(
      DutyEntryStyle.fromValue(const {'nameStyle': 'NEW', 'timed': 'yes'}),
      const DutyEntryStyle(),
    );
  });
}
