import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

void main() {
  test('writes times and lengths', () {
    expect(DutyWords.clock(7 * 60), '07:00');
    expect(DutyWords.clock(25 * 60 + 5), '01:05');
    expect(DutyWords.hours(DutyType.builtInById['N']!), '23:00–07:00');
    expect(DutyWords.hours(DutyType.builtInById['O']!), isNull);
    expect(DutyWords.length(0), '0분');
    expect(DutyWords.length(50), '50분');
    expect(DutyWords.length(120), '2시간');
    expect(DutyWords.length(640), '10시간 40분');
  });

  test('writes stretches of days', () {
    String span(String from, String to, {bool withMonth = false}) =>
        DutyWords.span(dutyDate(from), dutyDate(to), withMonth: withMonth);
    expect(span('2026-12-22', '2026-12-24'), '22–24일');
    expect(span('2026-12-22', '2026-12-22'), '22일');
    expect(span('2026-12-22', '2026-12-24', withMonth: true), '12월 22–24일');
    expect(span('2026-12-30', '2027-01-02'), '12월 30일–1월 2일');
  });

  test('puts days that follow each other together', () {
    String list(List<int> days) => DutyWords.dayList([
      for (final day in days) DateTime.utc(2026, 12, day),
    ]);
    expect(list([1, 2, 3, 7, 9, 10]), '1–3, 7, 9–10일');
    expect(list([7]), '7일');
    expect(list([]), '');
  });

  test('writes leave in days', () {
    expect(DutyWords.quarters(4), '1일');
    expect(DutyWords.quarters(6), '1.5일');
    expect(DutyWords.quarters(1), '0.25일');
    expect(DutyWords.quarters(0), '0일');
  });

  test('writes sums with separators', () {
    expect(DutyWords.grouped(1234000), '1,234,000');
    expect(DutyWords.grouped(999), '999');
    expect(DutyWords.grouped(-1000), '-1,000');
    expect(DutyWords.average(6.96), '7');
    expect(DutyWords.average(6.25), '6.3');
  });

  test('says when as one would', () {
    final now = dutyTime('2026-12-08 15:05');
    String near(String at) => DutyWords.near(dutyTime(at), now);
    expect(near('2026-12-08 15:30'), '오늘');
    expect(near('2026-12-08 23:00'), '오늘 밤');
    expect(near('2026-12-09 07:00'), '내일');
    expect(near('2026-12-09 23:00'), '내일 밤');
    expect(near('2026-12-10 23:00'), '모레');
    expect(near('2026-12-12 07:00'), '12월 12일');
  });
}
