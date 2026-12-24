import 'package:duty_it/app/core/utils/job_work_hours.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  JobWorkHours parse(String text, {String title = '', String duties = ''}) =>
      JobWorkHours.parse(text, title: title, duties: duties)!;
  List<String> shifts(JobWorkHours hours) => [
    for (final shift in hours.shifts) '$shift',
  ];

  group('a day\'s hours', () {
    test('are read from Work24\'s form', () {
      final hours = parse(
        '평일 : (근무시간) (오전) 9시 00분 ~ (오후) 6시 00분, 주 5일 근무, '
        '평균근무시간 : 40',
      );
      expect(shifts(hours), ['09:00 – 18:00']);
      expect(hours.summary, '09:00 – 18:00');
      expect(hours.week, ['주 5일', '주 40시간']);
      // The rest says it all.
      expect(hours.text, isNull);
    });

    test('keep the employer\'s words when they say more', () {
      final hours = parse('평일 08:30~17:30(부서 사정에 따라 변동 가능)');
      expect(shifts(hours), ['평일 08:30 – 17:30']);
      expect(hours.text, '평일 08:30~17:30(부서 사정에 따라 변동 가능)');
    });

    test('are told apart by weekday', () {
      final saturday = parse(
        '평일 : 월~금 08:30~17:30 (휴게 1시간 포함)\r\n토 : 08:30~13:00, 주 6일 근무',
      );
      expect(shifts(saturday), ['월–금 08:30 – 17:30', '토요일 08:30 – 13:00']);
      expect(saturday.summary, '08:30 – 17:30');
      expect(saturday.worksSaturdays, isTrue);

      final uneven = parse(
        '평일 : 월/화/목/금 08:30 ~ 17:10\r\n수/토 08:30 ~ 13:10, 주 6일 근무',
      );
      expect(uneven.summary, '요일마다 달라요');
    });

    test('say more than what they are called', () {
      final hours = parse('주간 상근직. 평일 08:30~17:30, 토요일 08:30~12:30');
      expect(hours.headline, '오전 8시 30분부터 오후 5시 30분까지, 토요일에도 일해요');
      expect(hours.text, isNull);
    });

    test('leave breaks out', () {
      final hours = parse('08:40~17:40, 휴게시간 12:00 ~ 13:00');
      expect(shifts(hours), ['08:40 – 17:40']);
    });
  });

  group('shifts', () {
    test('are read whichever way they are written', () {
      const expected = [
        '데이 07:00 – 15:00',
        '이브닝 14:30 – 22:00',
        '나이트 21:30 – 07:00',
      ];
      for (final text in [
        '평일 : 데이 07:00 ~ 15:00\r\n이브닝  14:30~22:00\r\n나이트 21:30~07:00',
        '3교대 근무(D 07:00~15:00, E 14:30~22:00, N 21:30~07:00)',
        'N) 21:30 ~ 익일 07:00 D) 7:00 ~ 15:00 E) 14:30 ~ 22:00',
      ]) {
        final hours = parse(text);
        expect(shifts(hours), expected, reason: text);
        expect(hours.summary, '3교대', reason: text);
        expect(hours.shifts.map((shift) => shift.time), [
          ShiftTime.day,
          ShiftTime.evening,
          ShiftTime.night,
        ]);
      }
    });

    test('can go on from the evening through the night', () {
      for (final text in [
        '평일 : ** EN근무 (월 10일)\n시간: 15:00 ~ 익일 08:00\n** D근무\nD : 08:00~16:30',
        '데이 08:00~16:30\nEN (이브나이트)\n15:00~08:00',
      ]) {
        final hours = parse(text);
        expect(shifts(hours), [
          '데이 08:00 – 16:30',
          'EN 15:00 – 08:00',
        ], reason: text);
        expect(hours.shifts.map((shift) => shift.times), [
          {ShiftTime.day},
          {ShiftTime.evening, ShiftTime.night},
        ], reason: text);
      }
      final only = parse('EN 17:00~08:30').shifts.single;
      expect('$only', 'EN 17:00 – 08:30');
      expect(only.times, {ShiftTime.evening, ShiftTime.night});
    });

    test('shrink to the ones the title hires for', () {
      final hours = parse(
        '평일 : D : 07:30~15:30\r\nE : 14:00~22:00\r\nN : 22:00~08:00',
        title: '병동 간호사 모집 (N keep근무)',
      );
      expect(shifts(hours), ['나이트 22:00 – 08:00']);
      expect(hours.summary, '나이트 전담');
      expect(hours.isDedicated, isTrue);
      // What is not drawn can still be read.
      expect(hours.text, 'D : 07:30~15:30\nE : 14:00~22:00\nN : 22:00~08:00');
    });

    test('stay all there when the title hires other nurses too', () {
      const ward = '데이 06:30~15:30 이브닝 14:30~23:30 나이트 22:30~07:30';
      final beside = parse(ward, title: '간호사 채용 2명, E-keep 간호사 1명');
      expect(shifts(beside), hasLength(3));
      expect(beside.headline, '3교대 또는 이브닝 전담이에요');

      final only = parse(ward, title: 'E-keep 간호사 1명');
      expect(shifts(only), ['이브닝 14:30 – 23:30']);
      expect(only.headline, '이브닝 전담이에요');
    });

    test('are for others than those on regular hours', () {
      final hours = parse(
        '상근근무 09:00~18:00, 주간근무 07:00~16:00, '
        '오후근무 13:00~22:00, 심야근무 22:00~익일 07:00',
      );
      expect(hours.headline, '3교대 또는 상근이에요');
      expect(shifts(hours), hasLength(4));
      expect(hours.text, isNull);
    });

    test('are not all of a posting that has weekday work too', () {
      final hours = parse(
        '병동 3교대. 수술실 평일 08:00~17:00 및 격주 콜대기, '
        '내시경실 평일 08:30~17:30',
      );
      expect(hours.headline, '3교대 또는 상근이에요');
      expect(hours.text, startsWith('병동 3교대.'));
      expect(parse('3교대 또는 주근제(부서에 따라 변경 가능)').headline, '3교대 또는 상근이에요');
      expect(
        parse('', title: '간호사(병동 3교대/병동 주간근무/나이트 전담) 구인').headline,
        '3교대 등 3가지 근무가 있어요',
      );
    });

    test('keep a code that does not fit the time of day', () {
      final hours = parse('D1 06:00~13:00\nD2 06:00~15:30\nE 09:00~16:00');
      expect(shifts(hours).last, 'E 09:00 – 16:00');
      expect(hours.shifts.last.time, ShiftTime.day);
    });

    test('do not come from hours that contradict the title', () {
      final hours = parse(
        '평일 : (근무시간) (오전) 9시 00분 ~ (오후) 6시 00분, 주 5일 근무',
        title: '병동 3교대 간호사 채용',
      );
      expect(hours.shifts, isEmpty);
      expect(hours.summary, '3교대');
      expect(hours.text, '09:00 – 18:00');
      expect(hours.isUnclear, isTrue);
    });

    test('stay words when the posting gives no hours', () {
      expect(parse('', title: '병동 간호사(3교대) 모집').summary, '3교대');
      final hours = parse('3교대 근무 가능자');
      expect(hours.shifts, isEmpty);
      expect(hours.summary, '3교대');
      expect(parse('시간제, 4시간').summary, isNull);
    });
  });

  group('the duties', () {
    const nineToSix =
        '평일 : (근무시간) (오전) 9시 00분 ~ (오후) 6시 00분, 주 5일 근무, 평균근무시간 : 40';

    test('tell the shifts the hours leave out', () {
      final hours = parse(
        '평일 : (근무시간) (오전) 7시 00분 ~ (오후) 3시 00분, 주 5일 근무',
        duties:
            '병동 간호 업무\r\nD - 07:00 ~ 15:00\r\nE - 14:00 ~ 22:00\r\n'
            'N - 21:30 ~ 07:30 (휴게시간 1시간)\r\n4대보험',
      );
      expect(shifts(hours), [
        '데이 07:00 – 15:00',
        '이브닝 14:00 – 22:00',
        '나이트 21:30 – 07:30',
      ]);
      expect(hours.summary, '3교대');
      // Of the duties, only what is about the hours.
      expect(hours.text, 'N - 21:30 ~ 07:30 (휴게시간 1시간)');
    });

    test('tell the Saturdays the hours leave out', () {
      final hours = parse(
        nineToSix,
        duties: '[근무시간]\r\n평일: 09:00~18:00\r\n토요일: 09:00~13:00',
      );
      expect(shifts(hours), ['평일 09:00 – 18:00', '토요일 09:00 – 13:00']);
      expect(hours.worksSaturdays, isTrue);
    });

    test('tell that the work takes turns', () {
      final hours = parse(nineToSix, duties: '병동 간호에 관한 사항(3교대 근무)');
      expect(hours.shifts, isEmpty);
      expect(hours.summary, '3교대');
      expect(hours.isUnclear, isTrue);
    });

    test('are left alone where they may be about something else', () {
      for (final duties in [
        '3교대에 지치신 선생님들께 추천해요',
        '3교대 근무는 아니며 콜 발생합니다.',
        '병동 간호사: 3교대, 외래 간호사: 상근',
        '접수 방법: 09:00-17:00 전화, 이메일 접수',
      ]) {
        final hours = parse(nineToSix, duties: duties);
        expect(shifts(hours), ['09:00 – 18:00'], reason: duties);
        expect(hours.summary, '09:00 – 18:00', reason: duties);
      }
    });

    test('can have two sets of hours for one shift', () {
      final hours = parse(
        nineToSix,
        duties:
            '- 근무시간: D : 07:00~16:00\nD: 09:00~18:00\n'
            'E : 13:00~22:00\nN: 21:30~익일08:00',
      );
      expect(shifts(hours), [
        '데이 07:00 – 16:00',
        '데이 09:00 – 18:00',
        '이브닝 13:00 – 22:00',
        '나이트 21:30 – 08:00',
      ]);
      expect(hours.headline, '3교대로 일해요');
      expect(hours.otherwise, isNull);
    });

    test('put hours in doubt that are not the same', () {
      for (final duties in [
        '근무시간 08:30 ~ 17:30 , 주 5일 근무',
        '주5일 근무, 8시40분 - 18시',
        '근무시간은 오전7:00~오후7:00 또는 오전9:00~오후9:00',
        '야간근무 가능자(야간 전담 우대)',
        '직종: 병동 교대 간호사',
        '24시 8일 (한달 8일 근무)',
      ]) {
        final hours = parse(nineToSix, duties: '병동 간호\n$duties\n4대보험');
        expect(hours.otherwise, duties, reason: duties);
        expect(hours.isInDoubt, isTrue, reason: duties);
        expect(hours.headline, '근무 시간은 확인이 필요해요', reason: duties);
        expect(hours.summary, '09:00 – 18:00', reason: duties);
      }
    });

    test('put nights in doubt that they rule out', () {
      const wards = 'D 07:00~15:00, E 14:30~22:00, N 21:30~07:00';
      for (final (text, title) in [(wards, ''), ('', '3교대 간호사 모집')]) {
        final hours = parse(text, title: title, duties: '야간근무는 없습니다.');
        expect(hours.otherwise, '야간근무는 없습니다', reason: '$title $text');
        expect(hours.isInDoubt, isTrue, reason: '$title $text');
      }
      for (final (text, duties) in [
        // One of its jobs.
        (wards, '- 외래: 야간근무 없음'),
        (wards, '주간 근무자는 나이트 근무 없음'),
        // Nothing that it goes against.
        ('데이 07:00~15:00, 이브닝 14:00~22:00', '나이트 근무 없음'),
        (nineToSix, '야간근무 없음'),
      ]) {
        expect(parse(text, duties: duties).otherwise, isNull, reason: duties);
      }
    });

    test('are told of nights by the hours themselves', () {
      final hours = parse('평일 : D 09:00~18:00\nN 근무 가능자');
      expect(hours.otherwise, 'N 근무 가능자');
      expect(hours.isInDoubt, isTrue);
    });

    test('do not put them in doubt over anything else', () {
      for (final duties in [
        '근무시간 : 오전 9시 ~ 오후 6시 (휴게시간 12:00~13:00)',
        '접수 시간 08:30~17:30',
        '병원 설명회 : 14:00~17:00',
        '점심시간 13:00~14:00',
        '- 08:30 ~ 17:.30 근무',
        '3교대 근무는 아니며 콜 발생합니다.',
        '야간 수당 별도 지급',
      ]) {
        final hours = parse(nineToSix, duties: duties);
        expect(hours.otherwise, isNull, reason: duties);
      }
    });

    test('fill in what the hours leave open without a doubt', () {
      final hours = parse(
        '평일 : (근무시간) (오전) 7시 00분 ~ (오후) 3시 00분, 주 5일 근무',
        title: '3교대 간호사, 나이트 전담 간호사 채용',
        duties: '나이트 전담 간호사(1명: 오후10시~익일 07:30)',
      );
      expect(hours.isUnclear, isTrue);
      expect(hours.otherwise, '나이트 전담 간호사(1명: 오후10시~익일 07:30)');
      expect(hours.isInDoubt, isFalse);
      expect(hours.headline, '3교대 또는 나이트 전담이에요');
    });

    test('do not repeat hours that could not be drawn', () {
      final hours = parse(
        'N간호사: 21:00-익일 08:30\nD/E간호사: D.06:40~16:10, E.13:00~22:00',
        duties: 'D 06:40 ~16:10 E 13:00-22:00(OFF8일)',
      );
      expect(hours.otherwise, isNull);
    });

    test('do not replace hours that could not be read', () {
      const text = 'N 21:30~07:30\nN keep 21:00~08:00';
      final hours = parse(
        text,
        duties: 'D 07:00~16:00\nE 13:00~22:00\nN 21:30~07:30',
      );
      expect(hours.shifts, isEmpty);
      expect(hours.text, text);
    });
  });

  test('turns can be told with the pay or the licences', () {
    JobWorkHours? hours(String alsoTyped) =>
        JobWorkHours.parse('', alsoTyped: alsoTyped);

    expect(hours('병동 3교대 야간근무 6개 기준으로 표시')!.summary, '3교대');
    expect(hours('· 3교대 근무 가능자')!.summary, '3교대');
    expect(hours('2. 간호사(외래) - 상근(1명)\n3. 간호조무사(병동) - 3교대(1명)')!.summary, '상근');
    expect(hours('간호조무사(병동) - 3교대(1명)'), isNull);
    expect(hours('회사 내규에 따름'), isNull);
  });

  test('days off and night shifts are counted when they are given', () {
    (String?, String?) counts(String text) {
      final hours = parse('D 08:00~16:00, $text');
      return (hours.monthlyOffs, hours.monthlyNights);
    }

    expect(counts('월 9개 OFF, 나이트 5개'), ('9', '5'));
    expect(counts('3교대(N3, OFF10)'), ('10', '3'));
    expect(counts('신규 N-7, E-7 기준'), (null, '7'));
    expect(counts('OFF 8일 / Night 4일'), ('8', '4'));
    expect(counts('off : 8~9일'), ('8~9', null));
    // The first number is the nights'.
    expect(counts('night / off : 7개 / 10개'), ('10', '7'));
    // Times and extra pay count nothing.
    expect(counts('N 22:00~08:00, 나이트 1개당 9만원'), (null, null));
  });

  group('the employer\'s words', () {
    test('are cut to the lines that say more than the shifts', () {
      final hours = parse(
        '3교대 근무\r\n'
        'D : 07:00~15:00\r\nE : 14:00~22:00\r\nN : 21:30~07:30\r\n'
        '월 9개 OFF\r\n'
        '공휴일 근무 시 휴일수당 지급',
      );
      expect(hours.shifts, hasLength(3));
      expect(hours.monthlyOffs, '9');
      expect(hours.text, '공휴일 근무 시 휴일수당 지급');
    });

    test('keep the breaks, which are not drawn', () {
      final hours = parse(
        'D 07:00~16:00\r\nE 14:00~23:00\r\n(휴게시간)\r\n'
        'D 12:00~13:00\r\nE 18:00~19:00',
      );
      expect(shifts(hours), ['데이 07:00 – 16:00', '이브닝 14:00 – 23:00']);
      expect(hours.text, '(휴게시간)\nD 12:00~13:00\nE 18:00~19:00');
    });

    test('are left out when the answer says the same', () {
      expect(parse('3교대 근무').text, isNull);
      expect(parse('주 5일, 통상근무').text, isNull);
      expect(parse('3교대 근무 가능자').text, '3교대 근무 가능자');
    });

    test('answer for part-time work, whatever they say of full-time', () {
      final hours = parse('단시간(6H). 휴게시간 포함, 근무시간 4시간 30분. 상근 08:30~17:30');
      expect(hours.summary, isNull);
      expect(hours.headline, '공고에 이렇게 적혀 있어요');
      expect(hours.text, startsWith('단시간(6H)'));
    });

    test('are not summed up by the day when there are nights', () {
      const text = '주간 근무 : 9:00~18:00\n야간 1 : 18:00~07:00\n야간 2 : 20:00~09:00';
      final hours = parse(text);
      expect(hours.headline, '공고에 이렇게 적혀 있어요');
      expect(hours.text, text);

      expect(parse('주간 근무(월~토), 야간 근무 없음').headline, '주간으로 일해요');
      expect(parse('주간 상근직, CALL 근무').headline, '상근으로 일해요');
    });

    test('tell the days that nothing else does', () {
      const text = 'S 09:00~17:30\nEN (이브나이트) 17:30~익일 08:00 (주3일)';
      expect(parse('$text, 주 5일 근무').text, contains('(주3일)'));
      expect(parse('주 40시간, 월~금 통상근무').text, '주 40시간, 월~금 통상근무');
    });

    test('stay whole when the shifts cannot be told apart', () {
      const text = '08:30~17:30\nD 07:00~15:00';
      final hours = parse(text);
      expect(hours.shifts, isEmpty);
      expect(hours.text, text);
    });
  });

  test('the answer is said in a sentence', () {
    String headline(String text, {String title = ''}) =>
        parse(text, title: title).headline;
    expect(
      headline('D 07:00~15:00, E 14:30~22:00, N 21:30~07:00'),
      '데이·이브닝·나이트 3교대예요',
    );
    expect(headline('3교대 근무'), '3교대로 일해요');
    expect(headline('22:00~08:00', title: '간호사 모집(N keep)'), '나이트 전담이에요');
    expect(headline('09:00~18:00'), '오전 9시부터 오후 6시까지 일해요');
    expect(headline('15:00~익일 08:00'), '오후 3시부터 오전 8시까지 일해요');
    // The times alone would not tell that this takes a whole day.
    expect(headline('격일 09:00~익일 09:00'), '오전 9시부터 다음 날 오전 9시까지 일해요');
    expect(
      headline('월~금 08:30~17:30, 토 08:30~13:00'),
      '오전 8시 30분부터 오후 5시 30분까지, 토요일에도 일해요',
    );
    expect(headline('월/화/목/금 08:30~17:10, 수/토 08:30~13:10'), '요일마다 근무 시간이 달라요');
    expect(headline('시간제, 4시간'), '공고에 이렇게 적혀 있어요');
    expect(headline('주 5일, 주 40시간'), '주 5일, 주 40시간 일해요');
  });

  test('nothing is read from nothing', () {
    expect(JobWorkHours.parse(''), isNull);
    expect(JobWorkHours.parse(' - '), isNull);
  });

  test('a clinic\'s timetable is read as fast as any text', () {
    // A page's table comes as one line, a cell after another.
    final timetable =
        '진료 시간표 ${'오전 ' * 16}${'오후 ' * 16}휴진\n'
        '외래 간호사 09:00~18:00';
    final watch = Stopwatch()..start();
    final hours = parse(timetable);
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    expect(shifts(hours), ['09:00 – 18:00']);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('times are said the way people say them', () {
    expect(JobShift.spoken(7 * 60), '오전 7시');
    expect(JobShift.spoken(12 * 60), '낮 12시');
    expect(JobShift.spoken(22 * 60 + 30), '오후 10시 30분');
    expect(JobShift.spoken(24 * 60), '밤 12시');
    expect(JobShift.clock(24 * 60), '24:00');
    expect(JobShift.clock(32 * 60), '08:00');
  });
}
