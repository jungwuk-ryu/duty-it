import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/job_roster.dart';
import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const day = ShiftTime.day;
  const evening = ShiftTime.evening;
  const night = ShiftTime.night;

  JobRoster read(String hours, {String title = '병동 간호사 모집'}) =>
      JobRoster.of(JobPosting(id: 1, title: title, workdayWorkhrCont: hours));

  test('a ward that rotates has its shifts', () {
    for (final (hours, title, choices, caption) in [
      (
        'D 07:00~15:00, E 14:00~22:00, N 21:30~07:30, 3교대',
        '병동 간호사',
        [
          {day, evening, night},
        ],
        '3교대',
      ),
      (
        '',
        '3교대 간호사 모집',
        [
          {day, evening, night},
        ],
        '3교대',
      ),
      (
        '',
        '나이트 전담 간호사',
        [
          {night},
        ],
        '나이트 전담',
      ),
      (
        '데이 07:00~15:00, 이브닝 14:00~22:00',
        '병동 간호사',
        [
          {day, evening},
        ],
        '데이·이브닝',
      ),
    ]) {
      final roster = read(hours, title: title);
      expect(roster.choices, choices, reason: '$title $hours');
      expect(roster.caption, caption, reason: '$title $hours');
      expect(roster.hours, isNull);
      expect(roster.words, isNull);
    }
  });

  test('a daytime job has its hours', () {
    final office = read('09:00~18:00, 주 5일 근무, 평균근무시간 : 40');
    expect(office.choices, [
      {day},
    ]);
    expect(office.hours, '9:00–18:00');
    expect(office.caption, '주 5일');
    expect(office.spoken, '오전 9시부터 오후 6시까지 일해요');

    final clinic = read('월~금 08:30~17:30, 토요일 08:30~12:30');
    expect(clinic.hours, '8:30–17:30');
    expect(clinic.caption, '토요일도 근무');

    // The posting gives no more than the word.
    expect(read('상근').hours, '상근');
    // Day shifts on a ward are a shift of the roster.
    expect(read('', title: '데이 전담 간호사').hours, isNull);
  });

  test('a short visit is no evening shift', () {
    final visit = read('16:30~17:30, 주 5일 근무');
    expect(visit.hours, '16:30–17:30');
    expect(visit.times, {evening});

    final late = read('13:00~22:00');
    expect(late.hours, isNull);
    expect(late.caption, '13:00–22:00');
  });

  test('a shift from the evening through the night is both', () {
    final roster = read('D 08:00~16:30\nEN 15:00~08:00');
    expect(roster.choices, [
      {day, evening, night},
    ]);
    expect(roster.keepsTo({day, night}), isFalse);
  });

  test('what cannot be drawn is said', () {
    final blank = read('');
    expect(blank.words, '근무 미등록');
    expect(blank.choices, isEmpty);
    expect(read('방문간호 스케쥴에 의거하여 근무시간이 조정됩니다.').words, '공고 참고');
    expect(read('주 40시간').words, '주 40시간');
    expect(read('교대 근무').words, '교대');

    // The shifts of one of its jobs are not those of all.
    final some = read('외래 간호사 상근. 병동 간호사 교대.');
    expect(some.words, '상근·교대');
    expect(some.hours, isNull);
    expect(some.keepsTo({day}), isTrue);
  });

  test('is read out with what is drawn', () {
    for (final (hours, spoken) in [
      ('', '근무 시간 미등록'),
      ('방문간호 스케쥴에 의거하여 근무시간이 조정됩니다.', '근무 시간은 공고 참고'),
      ('D 07:00~15:00, E 14:00~22:00, N 21:30~07:30', '데이·이브닝·나이트 3교대예요'),
      ('07:00~16:00\n09:00~18:00\n13:00~22:00', '데이·이브닝 근무, 근무 시간대가 3가지예요'),
      (
        '월/수/금 09:00~18:00, 화/목 09:00~20:00, 토 09:00~13:00',
        '주간 근무, 토요일도 근무, 요일마다 근무 시간이 달라요',
      ),
    ]) {
      expect(read(hours, title: '간호사 모집').spoken, spoken, reason: hours);
    }
  });

  test('a posting keeps to the shifts of any one of its jobs', () {
    final ward = read('', title: '3교대 간호사 모집');
    expect(ward.keepsTo({day, evening, night}), isTrue);
    expect(ward.keepsTo({day, evening}), isFalse);

    final either = read('3교대 또는 상근');
    expect(either.choices, hasLength(2));
    expect(either.keepsTo({day}), isTrue);
    expect(either.keepsTo({night}), isFalse);

    expect(read('', title: '나이트 전담').keepsTo({night}), isTrue);
    // Nobody can tell.
    expect(read('').keepsTo({day, evening}), isFalse);
  });
}
