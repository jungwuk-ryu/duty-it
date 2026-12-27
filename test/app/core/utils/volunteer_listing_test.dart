import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_listing.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_volunteer_server.dart';

void main() {
  // Noon in Korea, on a Sunday.
  setUp(() => VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3));
  tearDown(() => VolunteerListing.clock = DateTime.now);

  final sunday = DateTime.utc(2026, 12, 27);
  final wednesday = DateTime.utc(2026, 12, 30);
  final saturday = DateTime.utc(2027, 1, 2);
  const weekend = {Weekday.saturday, Weekday.sunday};
  const event = {VolunteerSource.duit};

  List<String> facts(VolunteerProgram program) => [
    for (final (text, _) in VolunteerListing.of(program).facts) text,
  ];

  group('whether it runs when someone is free', () {
    VolunteerFit on(DateTime day, VolunteerProgram program) =>
        VolunteerListing.of(program).fit(VolunteerFreeTime(days: {day}));

    test('goes by the days it runs on', () {
      final weekends = volunteerProgram(1, weekdays: weekend);
      expect(on(saturday, weekends), VolunteerFit.yes);
      expect(on(wednesday, weekends), VolunteerFit.no);
      expect(on(saturday, volunteerProgram(1)), VolunteerFit.unsure);
    });

    test('is a no outside of its period, whatever else nobody can tell', () {
      final over = volunteerProgram(1, end: DateTime.utc(2027, 1, 1));
      final later = volunteerProgram(1, start: DateTime.utc(2027, 1, 3));
      expect(on(saturday, over), VolunteerFit.no);
      expect(on(saturday, later), VolunteerFit.no);
    });

    test('is not known without a period', () {
      final program = volunteerProgram(
        1,
        hasPeriod: false,
        weekdays: {Weekday.saturday},
      );
      expect(on(saturday, program), VolunteerFit.unsure);
      expect(on(wednesday, program), VolunteerFit.no);
    });

    test('is a no until it takes applications', () {
      final upcoming = volunteerProgram(
        1,
        status: VolunteerStatus.upcoming,
        opens: DateTime.utc(2027, 1, 9),
        weekdays: weekend,
      );
      expect(on(saturday, upcoming), VolunteerFit.no);
      expect(on(DateTime.utc(2027, 1, 9), upcoming), VolunteerFit.yes);
    });

    test('several sessions do not tell which hours go with which day', () {
      const morning = VolunteerTimeSlot.morning;
      const afternoon = VolunteerTimeSlot.afternoon;
      // For all one knows, on Saturday mornings and Monday afternoons.
      VolunteerFit fit(VolunteerFreeTime free, {int sessions = 2}) =>
          VolunteerListing.of(
            volunteerProgram(
              1,
              weekdays: {Weekday.monday, Weekday.saturday},
              timeSlots: {morning, afternoon},
              openSessionCount: sessions,
            ),
          ).fit(free);
      const saturdayAfternoon = VolunteerFreeTime(
        weekdays: {Weekday.saturday},
        timeSlots: {afternoon},
      );
      expect(fit(saturdayAfternoon), VolunteerFit.unsure);
      expect(fit(saturdayAfternoon, sessions: 1), VolunteerFit.yes);
      expect(
        fit(
          const VolunteerFreeTime(
            weekdays: weekend,
            timeSlots: {morning, afternoon},
          ),
        ),
        VolunteerFit.yes,
        reason: 'whichever is on Saturdays, its hours will do',
      );
      expect(
        fit(
          const VolunteerFreeTime(
            weekdays: {Weekday.monday, Weekday.saturday},
            timeSlots: {afternoon},
          ),
        ),
        VolunteerFit.yes,
        reason: 'whichever is in the afternoon, its day will do',
      );
    });

    test('one of several days is enough', () {
      final free = VolunteerFreeTime(days: {wednesday, saturday});
      expect(
        VolunteerListing.of(volunteerProgram(1, weekdays: weekend)).fit(free),
        VolunteerFit.yes,
      );
    });

    test('takes the day and the hours both', () {
      VolunteerFit fit({
        Set<Weekday> weekdays = const {},
        Set<VolunteerTimeSlot> timeSlots = const {},
      }) =>
          VolunteerListing.of(
            volunteerProgram(1, weekdays: weekdays, timeSlots: timeSlots),
          ).fit(
            const VolunteerFreeTime(
              weekdays: weekend,
              timeSlots: {VolunteerTimeSlot.morning},
            ),
          );
      const morning = {VolunteerTimeSlot.morning};
      const evening = {VolunteerTimeSlot.evening};
      expect(fit(weekdays: weekend, timeSlots: morning), VolunteerFit.yes);
      expect(fit(weekdays: weekend), VolunteerFit.unsure);
      expect(fit(timeSlots: morning), VolunteerFit.unsure);
      expect(fit(weekdays: weekend, timeSlots: evening), VolunteerFit.no);
      expect(fit(timeSlots: evening), VolunteerFit.no);
      expect(
        fit(weekdays: {Weekday.monday}, timeSlots: morning),
        VolunteerFit.no,
      );
    });

    test('is a yes to any time', () {
      expect(
        VolunteerListing.of(volunteerProgram(1)).fit(const VolunteerFreeTime()),
        VolunteerFit.yes,
      );
    });

    test('a day of the week that never comes again is none', () {
      // Ends on Thursday: its last Saturday is over.
      final ending = VolunteerListing.of(
        volunteerProgram(
          1,
          end: DateTime.utc(2026, 12, 31),
          weekdays: {...Weekday.values},
        ),
      );
      const saturdays = VolunteerFreeTime(weekdays: {Weekday.saturday});
      expect(ending.fit(saturdays), VolunteerFit.no);
      expect(ending.matching(saturdays), isEmpty);
      const weekends = VolunteerFreeTime(weekdays: weekend);
      expect(ending.fit(weekends), VolunteerFit.yes, reason: 'today');
      expect(ending.matching(weekends), {Weekday.sunday});

      // Nobody can tell its days, but none of them is a Saturday.
      final unknown = VolunteerListing.of(
        volunteerProgram(1, end: DateTime.utc(2026, 12, 31)),
      );
      expect(unknown.fit(saturdays), VolunteerFit.no);
      expect(unknown.fit(weekends), VolunteerFit.unsure);
    });

    test('today is over for it once its hours are', () {
      const morning = {VolunteerTimeSlot.morning};
      final sundays = volunteerProgram(
        1,
        weekdays: {Weekday.sunday},
        timeSlots: morning,
      );
      final lastOne = volunteerProgram(
        1,
        end: sunday,
        weekdays: {Weekday.sunday},
        timeSlots: morning,
      );
      const everySunday = VolunteerFreeTime(weekdays: {Weekday.sunday});

      VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 2, 59);
      expect(on(sunday, sundays), VolunteerFit.yes);
      expect(VolunteerListing.of(lastOne).activity?.$1, '12월 27일까지 활동');

      VolunteerListing.clock = () => DateTime.utc(2026, 12, 27, 3);
      expect(on(sunday, sundays), VolunteerFit.no);
      expect(on(DateTime.utc(2027, 1, 3), sundays), VolunteerFit.yes);
      expect(VolunteerListing.of(sundays).fit(everySunday), VolunteerFit.yes);
      expect(VolunteerListing.of(lastOne).fit(everySunday), VolunteerFit.no);
      expect(VolunteerListing.of(lastOne).activity?.$1, '남은 활동일 없음');
      expect(
        on(sunday, volunteerProgram(1, weekdays: {Weekday.sunday})),
        VolunteerFit.yes,
        reason: 'nobody can tell its hours',
      );
    });

    test('the hours of today that are over are none', () {
      const morning = {VolunteerTimeSlot.morning};
      const afternoon = {VolunteerTimeSlot.afternoon};
      // It is noon.
      VolunteerFit today(
        Set<VolunteerTimeSlot> hours,
        VolunteerProgram program,
      ) =>
          VolunteerListing.of(program)
              .fit(VolunteerFreeTime(days: {sunday}, timeSlots: hours));
      final allDay = volunteerProgram(
        1,
        weekdays: weekend,
        timeSlots: {...morning, ...afternoon},
      );
      expect(today(morning, allDay), VolunteerFit.no);
      expect(today(afternoon, allDay), VolunteerFit.yes);
      expect(today(morning, volunteerProgram(1)), VolunteerFit.no);
      expect(today(afternoon, volunteerProgram(1)), VolunteerFit.unsure);
      expect(
        VolunteerListing.of(allDay).fit(
          const VolunteerFreeTime(
            weekdays: {Weekday.sunday},
            timeSlots: morning,
          ),
        ),
        VolunteerFit.yes,
        reason: 'there is another Sunday morning',
      );
    });

    test('the days that match are the ones to mark', () {
      final listing = VolunteerListing.of(
        volunteerProgram(1, weekdays: {Weekday.saturday, Weekday.monday}),
      );
      expect(listing.matching(const VolunteerFreeTime()), isEmpty);
      expect(listing.matching(VolunteerFreeTime(days: {sunday, saturday})), {
        Weekday.saturday,
      });
      expect(listing.matching(const VolunteerFreeTime(weekdays: weekend)), {
        Weekday.saturday,
      });
    });
  });

  group('a program known only as an event', () {
    test('has no hours, period or deadline made up for it', () {
      // The server puts the first day for the last and for the deadline, and
      // the morning for the hour.
      final program = volunteerProgram(
        1,
        region: null,
        sigungu: null,
        sources: event,
        start: saturday,
        end: saturday,
        closes: saturday,
        timeSlots: {VolunteerTimeSlot.morning},
      );
      final listing = VolunteerListing.of(program);
      expect(listing.onlyDay, isNull);
      expect(listing.weekdays, isEmpty);
      expect(listing.timeSlots, isEmpty);
      expect(listing.lastDayToApply, isNull);
      expect(
        listing.fit(VolunteerFreeTime(days: {saturday})),
        VolunteerFit.unsure,
      );
      expect(facts(program), ['활동 기간·마감일·봉사시간은 공고에서 확인']);
    });

    test('keeps what it does say', () {
      final program = volunteerProgram(
        1,
        region: null,
        sigungu: null,
        sources: event,
        start: DateTime.utc(2027),
        end: DateTime.utc(2027, 12, 31),
        closes: DateTime.utc(2026, 12, 31),
        timeSlots: {VolunteerTimeSlot.evening},
      );
      expect(VolunteerListing.of(program).timeSlots, {
        VolunteerTimeSlot.evening,
      });
      expect(facts(program), ['1월 1일부터 활동', '4일 뒤 마감', '봉사시간은 공고에서 확인']);
    });

    test('is not one posted on a portal as well', () {
      final listing = VolunteerListing.of(
        volunteerProgram(
          1,
          sources: {VolunteerSource.duit, VolunteerSource.v1365},
          start: saturday,
          end: saturday,
          closes: saturday,
        ),
      );
      expect(listing.isEventOnly, isFalse);
      expect(listing.onlyDay, saturday);
      expect(listing.lastDayToApply, saturday);
    });
  });

  group('a title that names the day', () {
    VolunteerListing titled(
      String title, {
      Set<Weekday> weekdays = const {},
      Set<VolunteerTimeSlot> timeSlots = const {},
      Set<VolunteerSource> sources = event,
      int sessions = 1,
    }) => VolunteerListing.of(
      volunteerProgram(
        1,
        title: title,
        weekdays: weekdays,
        timeSlots: timeSlots,
        sources: sources,
        openSessionCount: sessions,
      ),
    );
    const morning = {VolunteerTimeSlot.morning};
    const afternoon = {VolunteerTimeSlot.afternoon};

    test('tells it where nothing else does', () {
      // The server makes up the morning for an event.
      final listing = titled('결원 모집 - 토요일 오후 외래 봉사', timeSlots: morning);
      expect(listing.weekdays, {Weekday.saturday});
      expect(listing.timeSlots, afternoon);
      expect(listing.spokenRhythm, '토요일 오후');
      expect(listing.intro, '결원 모집 - 토요일 오후 외래 봉사');
      expect(titled('센터 토요일 봉사 모집', sources: {VolunteerSource.vms}).weekdays, {
        Weekday.saturday,
      });
    });

    test('rules out the others, but promises nothing', () {
      final listing = titled('토요일 오후 외래 봉사', timeSlots: morning);
      VolunteerFit fit({
        Set<DateTime> days = const {},
        Set<Weekday> weekdays = const {},
        Set<VolunteerTimeSlot> timeSlots = const {},
      }) => listing.fit(
        VolunteerFreeTime(days: days, weekdays: weekdays, timeSlots: timeSlots),
      );
      expect(fit(days: {saturday}), VolunteerFit.unsure);
      expect(fit(days: {wednesday}), VolunteerFit.no);
      expect(fit(weekdays: weekend), VolunteerFit.unsure);
      expect(fit(weekdays: {Weekday.monday}), VolunteerFit.no);
      expect(fit(timeSlots: afternoon), VolunteerFit.unsure);
      expect(fit(timeSlots: morning), VolunteerFit.no);
      expect(listing.matching(VolunteerFreeTime(days: {saturday, wednesday})), {
        Weekday.saturday,
      });
    });

    test('is not believed over what is on record', () {
      final listing = titled(
        '토요일 오전 봉사',
        weekdays: {Weekday.friday, Weekday.saturday},
        timeSlots: afternoon,
        sources: {VolunteerSource.v1365},
      );
      expect(listing.weekdays, {Weekday.friday, Weekday.saturday});
      expect(listing.timeSlots, afternoon);
    });

    test('tells nothing with other days in it', () {
      for (final title in [
        '화요일~토요일 봉사',
        '화, 금요일 도시락 배달',
        '월수금요일 봉사',
        '평일, 토요일 도서 정리',
        '도서관 봉사 (월요일 휴관)',
        '도서관 봉사 (월요일은 휴관)',
        '봉사자 모집 (금요일까지)',
        '봉사자 모집 (금요일 18시 마감)',
        '봉사자 모집 (금요일 오후 6시까지 접수)',
        '원하는 요일에 신청',
      ]) {
        expect(titled(title).weekdays, isEmpty, reason: title);
      }
      for (final title in [
        '오전·오후 봉사',
        '봉사자 모집 (금요일 오후 6시까지 접수)',
        // Before the evening, and in it.
        '저녁 식사 돕기',
        '오후 7시 상담 봉사',
      ]) {
        expect(titled(title).timeSlots, isEmpty, reason: title);
      }
      expect(titled('토요일 오전 봉사', sessions: 3).weekdays, isEmpty);
      expect(titled('토요일 오전 봉사', sessions: 3).timeSlots, isEmpty);
    });
  });

  group('what one does there', () {
    String intro(
      String summary, {
      Set<VolunteerTimeSlot> timeSlots = const {},
      int sessions = 1,
    }) => VolunteerListing.of(
      volunteerProgram(
        1,
        summary: summary,
        timeSlots: timeSlots,
        openSessionCount: sessions,
      ),
    ).intro;

    test('leaves out that it is volunteering', () {
      expect(intro('외래에서 환자 안내를 돕는 봉사예요.'), '외래에서 환자 안내를 도와요');
      expect(intro('혈압을 재 드리는 봉사예요'), '혈압을 재 드려요');
      expect(intro('건강 캠페인을 하는 봉사예요'), '건강 캠페인을 해요');
      expect(intro('비대면 봉사예요'), '비대면 봉사예요');
    });

    test('names no half of the day that is only one of them', () {
      const both = {VolunteerTimeSlot.morning, VolunteerTimeSlot.afternoon};
      expect(
        intro('오전에 환자 안내를 돕는 봉사예요', timeSlots: both, sessions: 2),
        '환자 안내를 도와요',
      );
      expect(
        intro(
          '오전에 환자 안내를 돕는 봉사예요',
          timeSlots: {VolunteerTimeSlot.morning},
          sessions: 2,
        ),
        '오전에 환자 안내를 도와요',
      );
      expect(
        intro('오전에 환자 안내를 돕는 봉사예요', sessions: 2),
        '환자 안내를 도와요',
        reason: 'nobody can tell the hours of the other session',
      );
      expect(
        intro('오전에 환자 안내를 돕는 봉사예요', timeSlots: both),
        '오전에 환자 안내를 도와요',
        reason: 'from ten to two is both, to whoever keeps the record',
      );
    });

    test('leaves a time of day whole', () {
      String title(String title) => VolunteerListing.of(
        volunteerProgram(
          1,
          title: title,
          timeSlots: {VolunteerTimeSlot.morning, VolunteerTimeSlot.afternoon},
          openSessionCount: 2,
        ),
      ).title;
      expect(title('외래 안내 오후 1시-5시'), '외래 안내 오후 1시-5시');
      expect(title('외래 안내 (오전 / 주 1회)'), '외래 안내 (오전 / 주 1회)');
      expect(title('외래 안내 [오전]'), '외래 안내');
    });

    test('is the title without its organization where nobody summed it up', () {
      final listing = VolunteerListing.of(
        volunteerProgram(
          1,
          title: '해솔병원 병동 안내 봉사자 모집 (오전)',
          timeSlots: {VolunteerTimeSlot.morning, VolunteerTimeSlot.afternoon},
          openSessionCount: 2,
        ),
      );
      expect(listing.intro, '병동 안내 봉사자 모집');
      expect(listing.title, listing.intro);
    });

    test('an organization goes by its name, not its legal form', () {
      String name(String organization) =>
          VolunteerListing.of(volunteerProgram(1, organization: organization))
              .organization;
      expect(name('의료법인 해솔병원'), '해솔병원');
      expect(name('의)해솔의료재단'), '해솔의료재단');
    });
  });

  group('the facts', () {
    test('are where, who can join, and until when', () {
      expect(
        facts(
          volunteerProgram(
            1,
            closes: DateTime.utc(2026, 12, 28),
            tags: {VolunteerTag.nursePreferred, VolunteerTag.studentWelcome},
          ),
        ),
        ['서울 종로구', '간호사 우대', '학생 환영', '내일 마감'],
      );
    });

    test('a license is needed, or being a student', () {
      String condition(Set<VolunteerTag> tags) =>
          facts(volunteerProgram(1, region: null, sigungu: null, tags: tags))
              .first;
      expect(condition({VolunteerTag.licenseRequired}), '면허 필요');
      // "간호학과 재학생 또는 간호조무사 자격 보유자".
      expect(
        condition({VolunteerTag.licenseRequired, VolunteerTag.studentWelcome}),
        '자격 조건 있음',
      );
    });

    test('are read from the title where its portal has them only there', () {
      List<String> titled(
        String title, {
        Set<VolunteerTag> tags = const {},
        int sessions = 1,
      }) => facts(
        volunteerProgram(
          1,
          title: title,
          region: null,
          sigungu: null,
          tags: tags,
          openSessionCount: sessions,
        ),
      );
      expect(titled('[비대면] 점자책 만들기'), ['비대면', '마감일 미등록']);
      expect(titled('[비대면] 점자책 만들기', tags: {VolunteerTag.online}), [
        '비대면',
        '마감일 미등록',
      ], reason: 'once is enough');
      expect(titled('대면·비대면 말벗 봉사'), isNot(contains('비대면')));
      expect(facts(volunteerProgram(1, place: '온라인')), contains('비대면'));
      expect(
        facts(volunteerProgram(1, place: '재택봉사, 대면')),
        isNot(contains('비대면')),
      );

      expect(titled('단체 키트봉사: 색칠 공부책 만들기').first, '단체 봉사');
      expect(titled('도시락 배달 (단체봉사는 전화 문의)'), isNot(contains('단체 봉사')));

      for (final title in ['[모집완료] 급식 보조', '급식 보조 모집 종료', '급식 보조 [마감]']) {
        expect(titled(title), ['모집 마감'], reason: title);
      }
      for (final title in ['급식 보조 (모집 종료일 1월 5일)', '급식 보조 (마감 임박)']) {
        expect(titled(title), isNot(contains('모집 마감')), reason: title);
      }
      expect(
        titled('[모집완료] 급식 보조', sessions: 3),
        isNot(contains('모집 마감')),
        reason: 'the title is that of one of them',
      );
    });

    test('count down to the deadline', () {
      String deadline(DateTime? day, {int sessions = 1}) => VolunteerListing.of(
        volunteerProgram(1, closes: day, openSessionCount: sessions),
      ).deadline.$1;
      expect(deadline(sunday), '오늘 마감');
      expect(deadline(DateTime.utc(2026, 12, 28)), '내일 마감');
      expect(deadline(DateTime.utc(2027, 1, 5)), '9일 뒤 마감');
      expect(deadline(DateTime.utc(2027, 1, 6)), '1월 6일 마감');
      expect(deadline(DateTime.utc(2027, 12, 31)), '2027년 12월 31일 마감');
      expect(deadline(null), '마감일 미등록');
      expect(deadline(DateTime.utc(2026, 12, 26)), '모집 마감');
      expect(deadline(sunday, sessions: 3), '빠르면 오늘 마감');
    });

    test('one that takes applications later says from when', () {
      String upcoming(DateTime? opens) => VolunteerListing.of(
        volunteerProgram(1, status: VolunteerStatus.upcoming, opens: opens),
      ).deadline.$1;
      expect(upcoming(DateTime.utc(2027, 1, 9)), '1월 9일 모집 시작');
      expect(upcoming(null), '모집 예정');
    });

    test('a closed one says only that', () {
      final closed = volunteerProgram(
        1,
        status: VolunteerStatus.closed,
        end: DateTime.utc(2026, 12, 31),
        openSessionCount: 3,
        recruitCount: 2,
        appliedCount: 2,
      );
      expect(facts(closed), ['서울 종로구', '모집 마감']);
      expect(VolunteerListing.of(closed).isClosed, isTrue);
    });

    test('say when it starts, or that it ends soon', () {
      String? activity(DateTime start, DateTime end) =>
          VolunteerListing.of(volunteerProgram(1, start: start, end: end))
              .activity
              ?.$1;
      final began = DateTime.utc(2026, 10);
      expect(
        activity(DateTime.utc(2027, 1, 4), DateTime.utc(2027, 1, 29)),
        '1월 4일~29일 활동',
      );
      expect(
        activity(DateTime.utc(2027, 1, 18), DateTime.utc(2027, 2, 5)),
        '1월 18일~2월 5일 활동',
      );
      expect(
        activity(DateTime.utc(2027, 1, 4), DateTime.utc(2027, 6, 30)),
        '1월 4일부터 활동',
      );
      expect(activity(began, DateTime.utc(2027, 1, 24)), '1월 24일까지 활동');
      expect(activity(began, DateTime.utc(2027, 1, 25)), isNull);
      expect(activity(began, DateTime.utc(2026, 12, 26)), '남은 활동일 없음');
      expect(activity(saturday, saturday), isNull, reason: 'the date is told');
    });

    test('one whose days are all over says so', () {
      final saturdays = volunteerProgram(
        1,
        end: DateTime.utc(2026, 12, 31),
        weekdays: {Weekday.saturday},
      );
      expect(VolunteerListing.of(saturdays).activity?.$1, '남은 활동일 없음');
    });

    test('tell of sessions, and of as many applying as it takes', () {
      expect(
        facts(volunteerProgram(1, openSessionCount: 3)),
        contains('회차 3개'),
      );
      expect(
        facts(volunteerProgram(1, recruitCount: 5, appliedCount: 7)),
        contains('5명 모집에 7명 신청'),
      );
      // The numbers of several sessions say nothing of any one of them.
      expect(
        facts(
          volunteerProgram(
            1,
            openSessionCount: 3,
            recruitCount: 5,
            appliedCount: 7,
          ),
        ),
        isNot(contains('5명 모집에 7명 신청')),
      );
      expect(
        facts(volunteerProgram(1, recruitCount: 5, appliedCount: 4)),
        isNot(contains('5명 모집에 4명 신청')),
      );
    });
  });

  test('its days are read out in words', () {
    String spoken(
      Set<Weekday> weekdays, {
      Set<VolunteerTimeSlot> timeSlots = const {},
      DateTime? day,
    }) => VolunteerListing.of(
      volunteerProgram(
        1,
        weekdays: weekdays,
        timeSlots: timeSlots,
        start: day,
        end: day,
      ),
    ).spokenRhythm;
    expect(spoken(const {}), '요일 확인 필요');
    expect(
      spoken(const {}, timeSlots: {VolunteerTimeSlot.afternoon}),
      '오후, 요일 확인 필요',
    );
    expect(
      spoken(
        {...Weekday.values.where((day) => !day.isWeekend)},
        timeSlots: {VolunteerTimeSlot.morning},
      ),
      '평일 오전',
    );
    expect(
      spoken({
        Weekday.monday,
        Weekday.tuesday,
        Weekday.wednesday,
        Weekday.thursday,
      }),
      '월요일부터 목요일까지',
    );
    expect(spoken({Weekday.monday, Weekday.friday}), '월요일 금요일');
    expect(spoken({Weekday.monday}), '월요일');
    expect(
      spoken(const {}, day: saturday, timeSlots: {VolunteerTimeSlot.afternoon}),
      '1월 2일 토요일 오후',
    );
  });
}
