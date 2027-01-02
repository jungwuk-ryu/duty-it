import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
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
    expect(DutyWords.shortHours(DutyType.builtInById['N']!), '23–07');
    expect(DutyWords.shortHours(DutyType.builtInById['O']!), isNull);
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

  test('names days of several months', () {
    String dates(List<String> days) => DutyWords.datesList(days.map(dutyDate));
    expect(dates(['2026-12-22', '2026-12-23']), '12월 22–23일');
    expect(
      dates(['2026-12-22', '2026-12-31', '2027-01-01', '2027-01-03']),
      '12월 22, 31일, 1월 1, 3일',
    );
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

  test('sums a duty up in a line', () {
    String about(String id) => DutyWords.about(DutyType.builtInById[id]!);
    expect(about('D'), '07:00–15:00 · 8시간');
    expect(about('N'), '23:00–07:00 · 8시간');
    expect(about('V'), '연차 1일 사용');
    expect(about('hf'), '연차 0.5일 사용');
    expect(about('sk'), '연차 차감 없음');
    expect(about('em'), '당일에 쉬라고 한 날');
    expect(about('O'), '쉬는 날');
    expect(
      DutyWords.about(
        const DutyType(
          id: 's1',
          letter: '수',
          name: '수면 오프',
          kind: DutyKind.leave,
          sleepLeaveNights: 7,
        ),
      ),
      '한 달 나이트 7개를 넘으면 1일',
    );
    expect(
      DutyWords.about(
        const DutyType(id: 'x', letter: 'X', name: 'X', kind: DutyKind.unknown),
      ),
      contains('아직 모르는 근무'),
    );
  });

  test('counts down in two units at most', () {
    expect(DutyWords.countdown(400), [(6, '시간'), (40, '분')]);
    expect(DutyWords.countdown(360), [(6, '시간')]);
    expect(DutyWords.countdown(5), [(5, '분')]);
    expect(DutyWords.countdown(0), [(0, '분')]);
    expect(DutyWords.countdown(47 * 60 + 59), [(47, '시간'), (59, '분')]);
    expect(DutyWords.countdown(48 * 60), [(2, '일')]);
    expect(DutyWords.countdown(76 * 60 + 30), [(3, '일'), (4, '시간')]);
  });

  test('rounds estimates of money', () {
    expect(DutyWords.aboutWon(459330), '46만 원');
    expect(DutyWords.aboutWon(10000), '1만 원');
    expect(DutyWords.aboutWon(8400), '8,400원');
    expect(DutyWords.aboutWon(12345678), '1,235만 원');
  });

  test('tells a rest that is too short', () {
    RestGap gap(String first, String ids) =>
        dutyRoster(first, ids).shortRests.values.single;
    final evening = gap('2026-12-27', 'E D');
    expect(
      DutyWords.handover(evening.before, evening.after),
      '12월 27일 23:00 이브닝 퇴근 → 다음 날 07:00 출근.',
    );
    expect(DutyWords.shortfall(evening), '권장 11시간보다 3시간 짧음');

    final nights = gap('2026-12-24', 'N N O D');
    expect(
      DutyWords.handover(nights.before, nights.after),
      '12월 26일 07:00 나이트 퇴근 → 다음 날 07:00 출근.',
    );
    expect(DutyWords.shortfall(nights), contains('나이트 2번 뒤'));
  });

  test('tells a rest after coming back from standby', () {
    const standby = DutyType(
      id: 'c1',
      letter: '콜',
      name: '콜 대기',
      kind: DutyKind.call,
      startMinute: 18 * 60,
      endMinute: 8 * 60,
    );
    final gap = dutyRoster(
      '2026-12-27',
      'c1 D',
      types: const [standby],
      written: const {
        '2026-12-27': DutyDay(callOuts: [(start: 26 * 60, end: 28 * 60)]),
      },
    ).shortRests.values.single;
    expect(
      DutyWords.handover(gap.before, gap.after),
      '12월 28일 04:00 돌아와서 → 07:00 출근.',
    );
  });
}
