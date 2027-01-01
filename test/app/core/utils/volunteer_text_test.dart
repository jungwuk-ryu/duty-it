import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:flutter_test/flutter_test.dart';

VolunteerProgram _program({
  VolunteerStatus status = VolunteerStatus.open,
  DateTime? recruitStartDate,
  DateTime? recruitEndDate,
  WorkRegion? region,
  String? sigungu,
  String? place,
  List<VolunteerTag> tags = const [],
}) => VolunteerProgram(
  id: 1,
  title: '병동 보조 봉사',
  organization: const VolunteerOrganizationRef(id: 2, name: '서울대학교병원'),
  category: VolunteerCategory.medicalSite,
  status: status,
  recruitStartDate: recruitStartDate,
  recruitEndDate: recruitEndDate,
  region: region,
  sigungu: sigungu,
  place: place,
  tags: tags,
);

void main() {
  // Noon on 15 December 2026 in Korea.
  final now = DateTime.utc(2026, 12, 15, 3);

  group('recruitment', () {
    test('counts down to the deadline in Korean days', () {
      String status(DateTime end) =>
          VolunteerText.status(_program(recruitEndDate: end), now: now);
      expect(status(DateTime.utc(2026, 12, 18)), 'D-3');
      expect(status(DateTime.utc(2026, 12, 15)), '오늘 마감');
      expect(status(DateTime.utc(2026, 12, 14)), '마감');
      expect(VolunteerText.status(_program(), now: now), '모집 중');
    });

    test('says when an upcoming program opens', () {
      expect(
        VolunteerText.status(
          _program(
            status: VolunteerStatus.upcoming,
            recruitStartDate: DateTime.utc(2026, 12, 20),
          ),
          now: now,
        ),
        '12월 20일 모집 시작',
      );
      expect(
        VolunteerText.status(
          _program(
            status: VolunteerStatus.upcoming,
            recruitStartDate: DateTime.utc(2027, 1, 6),
          ),
          now: now,
        ),
        '2027년 1월 6일 모집 시작',
      );
      expect(
        VolunteerText.status(
          _program(status: VolunteerStatus.upcoming),
          now: now,
        ),
        '모집 예정',
      );
    });

    test('closed and unknown programs', () {
      expect(
        VolunteerText.status(_program(status: VolunteerStatus.closed)),
        '마감',
      );
      expect(
        VolunteerText.status(_program(status: VolunteerStatus.unknown)),
        isEmpty,
      );
      expect(VolunteerText.isCountingDown('D-3'), isTrue);
      expect(VolunteerText.isCountingDown('오늘 마감'), isTrue);
      expect(VolunteerText.isCountingDown('모집 중'), isFalse);
    });

    test('the page spells the state out', () {
      String page(VolunteerStatus status, [DateTime? end]) =>
          VolunteerText.pageStatus(status, end: end, now: now);
      const open = VolunteerStatus.open;
      expect(page(open, DateTime.utc(2026, 12, 18)), '모집 중 · D-3');
      expect(page(open, DateTime.utc(2026, 12, 15)), '모집 중 · 오늘 마감');
      expect(page(open, DateTime.utc(2026, 12, 14)), '모집 마감');
      expect(page(open), '모집 중');
      expect(page(VolunteerStatus.upcoming), '모집 예정');
      expect(page(VolunteerStatus.closed), '모집 마감');
      expect(page(VolunteerStatus.unknown), isEmpty);
    });
  });

  test('location: online, region and district, or the place', () {
    expect(
      VolunteerText.location(
        _program(
          region: WorkRegion.seoul,
          sigungu: '종로구',
          tags: [VolunteerTag.online],
        ),
      ),
      '비대면',
    );
    expect(
      VolunteerText.location(
        _program(region: WorkRegion.seoul, sigungu: '종로구'),
      ),
      '서울 종로구',
    );
    expect(
      VolunteerText.location(_program(region: WorkRegion.etc, place: '본관')),
      '본관',
    );
    expect(VolunteerText.location(_program()), isNull);
  });

  test('a region and a district are put together as one would say them', () {
    expect(VolunteerText.area(WorkRegion.incheon, '인천남동구'), '인천 남동구');
    expect(VolunteerText.area(WorkRegion.seoul, '서울시'), '서울');
    expect(VolunteerText.area(WorkRegion.daejeon, '대전광역시'), '대전');
    expect(VolunteerText.area(WorkRegion.gyeonggi, '광주시'), '경기 광주시');
    expect(VolunteerText.area(WorkRegion.busan, '부산진구'), '부산 부산진구');
    expect(VolunteerText.area(WorkRegion.jeju, '제주시'), '제주 제주시');
    expect(VolunteerText.area(WorkRegion.etc, '강남구'), '강남구');
  });

  test('a district of another region leaves both untold', () {
    expect(VolunteerText.area(WorkRegion.seoul, '김포시'), isNull);
    expect(VolunteerText.area(WorkRegion.busan, '기장군'), '부산 기장군');
    expect(VolunteerText.area(WorkRegion.busan, '강화군'), isNull);
    expect(
      VolunteerText.location(
        _program(region: WorkRegion.seoul, sigungu: '김포시', place: '해솔병원'),
      ),
      '해솔병원',
    );
  });

  test('days fold into everyday words', () {
    expect(VolunteerText.days(Weekday.values), '매일');
    expect(
      VolunteerText.days(Weekday.values.where((day) => !day.isWeekend)),
      '평일',
    );
    expect(VolunteerText.days([Weekday.sunday, Weekday.saturday]), '주말');
    expect(VolunteerText.days([Weekday.wednesday, Weekday.monday]), '월·수');
    expect(VolunteerText.days([Weekday.tuesday, Weekday.monday]), '월·화');
    expect(
      VolunteerText.days([
        Weekday.monday,
        Weekday.tuesday,
        Weekday.wednesday,
        Weekday.thursday,
      ]),
      '월~목',
    );
    expect(
      VolunteerText.days([Weekday.friday, Weekday.saturday, Weekday.sunday]),
      '금~일',
    );
    expect(VolunteerText.days(const []), isNull);
    expect(
      VolunteerText.schedule(
        [Weekday.monday],
        [VolunteerTimeSlot.morning, VolunteerTimeSlot.evening],
      ),
      '월 오전·저녁',
    );
    expect(VolunteerText.schedule(const [], VolunteerTimeSlot.values), isNull);
  });

  test('periods, headcounts and times', () {
    expect(
      VolunteerText.period(
        DateTime.utc(2026, 12, 11),
        DateTime.utc(2026, 12, 20),
        now: now,
      ),
      '12월 11일 ~ 12월 20일',
    );
    expect(
      VolunteerText.period(
        DateTime.utc(2026, 12, 28),
        DateTime.utc(2027, 1, 3),
        now: now,
      ),
      '12월 28일 ~ 2027년 1월 3일',
    );
    expect(
      VolunteerText.period(null, DateTime.utc(2026, 12, 20), now: now),
      '12월 20일까지',
    );
    expect(
      VolunteerText.period(DateTime.utc(2026, 12, 20), null, now: now),
      '12월 20일부터',
    );
    expect(
      VolunteerText.period(
        DateTime.utc(2026, 12, 20),
        DateTime.utc(2026, 12, 20),
        now: now,
      ),
      '12월 20일',
    );
    expect(VolunteerText.period(null, null), isNull);

    expect(VolunteerText.headcount(10, null), '10명 모집');
    expect(VolunteerText.headcount(10, 3), '10명 모집에 3명 신청');
    expect(VolunteerText.headcount(3, 5), '3명 모집에 5명 신청');
    expect(VolunteerText.headcount(0, 3), isNull);

    expect(VolunteerText.timeRange('09:00', '12:00'), '09:00 ~ 12:00');
    expect(VolunteerText.timeRange('09:00', null), '09:00부터');
    expect(VolunteerText.timeRange(null, '12:00'), '12:00까지');
    expect(VolunteerText.timeRange(null, null), isNull);
  });

  test('who may join, and at what age', () {
    expect(
      VolunteerText.eligibility(const [
        VolunteerEligibility.all,
        VolunteerEligibility.nurse,
        VolunteerEligibility.nursingStudent,
      ]),
      '간호학생·간호사',
    );
    expect(
      VolunteerText.eligibility(const [
        VolunteerEligibility.all,
        VolunteerEligibility.nurse,
      ]),
      '간호사',
    );
    expect(VolunteerText.eligibility(const [VolunteerEligibility.all]), isNull);

    expect(VolunteerText.age(18, 65), '18~65세');
    expect(VolunteerText.age(18, null), '18세 이상');
    expect(VolunteerText.age(null, 65), '65세 이하');
    expect(VolunteerText.age(20, 20), '20세');
    // Portals write 0 or 100 for "no limit".
    expect(VolunteerText.age(0, 100), isNull);
  });
}
