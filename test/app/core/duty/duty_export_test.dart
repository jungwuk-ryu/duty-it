import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_export.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  final from = dutyDate('2026-12-01');
  final to = dutyDate('2026-12-31');

  test('has a line for each day from the first duty to the last', () {
    final table = DutyExport.table(
      dutyRoster('2026-12-23', 'D N - O'),
      from: from,
      to: to,
    );
    expect(
      table,
      '날짜,요일,공휴일,근무,시작,끝,근무 시간\r\n'
      '2026-12-23,수,,데이,07:00,15:00,8\r\n'
      '2026-12-24,목,,나이트,23:00,07:00,8\r\n'
      '2026-12-25,금,성탄절,,,,\r\n'
      '2026-12-26,토,,오프,,,',
    );
  });

  test('says no more than the period asked for', () {
    final roster = dutyRoster('2026-11-29', 'D D D D');
    final lines = DutyExport.table(roster, from: from, to: to)!.split('\r\n');
    expect(lines.skip(1).map((line) => line.substring(0, 10)), [
      '2026-12-01',
      '2026-12-02',
    ]);
    expect(
      DutyExport.table(roster, from: dutyDate('2027-01-01'), to: to),
      isNull,
    );
    expect(
      DutyExport.table(
        roster,
        from: dutyDate('2027-01-01'),
        to: dutyDate('2027-01-31'),
      ),
      isNull,
    );
  });

  test('adds what was written down, and tells it from what was not', () {
    final table = DutyExport.table(
      dutyRoster(
        '2026-12-01',
        'D E',
        written: const {
          '2026-12-01': DutyDay(overtimeMinutes: 0, mealSkipped: true),
        },
      ),
      from: from,
      to: to,
      withRecords: true,
    )!;
    expect(table.split('\r\n'), [
      '날짜,요일,공휴일,근무,시작,끝,근무 시간,초과 근무(분),식사 못 함',
      '2026-12-01,화,,데이,07:00,15:00,8,0,O',
      '2026-12-02,수,,이브닝,15:00,23:00,8,,',
    ]);
  });

  test('has a column for call-outs only where there is standby', () {
    const standby = DutyType(
      id: 'c1',
      letter: '콜',
      name: '콜 대기, 수술실',
      kind: DutyKind.call,
      startMinute: 18 * 60,
      endMinute: 8 * 60,
    );
    String table({required bool withRecords}) => DutyExport.table(
      dutyRoster(
        '2026-12-01',
        'c1',
        types: const [standby],
        written: const {
          '2026-12-01': DutyDay(
            callOuts: [
              (start: 21 * 60, end: 22 * 60 + 30),
              (start: 26 * 60, end: 27 * 60),
            ],
          ),
        },
      ),
      from: from,
      to: to,
      withRecords: withRecords,
    )!;
    final records = table(withRecords: true);
    expect(records, contains('대기 중 불려 나간 시각'));
    // Of standby only the time called in is worked, and a comma in a name does
    // not split it.
    expect(
      records.split('\r\n').last,
      '2026-12-01,화,,"콜 대기, 수술실",18:00,08:00,2.5,,,21:00–22:30 02:00–03:00',
    );
    expect(
      table(withRecords: false).split('\r\n').last,
      '2026-12-01,화,,"콜 대기, 수술실",18:00,08:00,',
    );
  });

  test('writes hours as numbers a sheet can add up', () {
    DutyType day(String id, int minutes) => DutyType(
      id: id,
      letter: id,
      name: id,
      kind: DutyKind.day,
      startMinute: 7 * 60,
      endMinute: 7 * 60 + minutes,
    );
    final table = DutyExport.table(
      dutyRoster(
        '2026-12-01',
        'a1 a2 a3',
        types: [day('a1', 450), day('a2', 600), day('a3', 730)],
      ),
      from: from,
      to: to,
    )!;
    expect(
      [for (final line in table.split('\r\n').skip(1)) line.split(',').last],
      ['7.5', '10', '12.17'],
    );
  });
}
