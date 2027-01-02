import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_ideas.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// Nights on the 8th and 9th, then four days off, and an early start.
final _roster = dutyRoster('2026-12-07', 'E N N O O O O D');

List<DayPlan> Function(DateTime) _plans(Map<String, DayPlan> plans) =>
    (day) => [
      for (final MapEntry(key: date, :value) in plans.entries)
        if (dutyDate(date) == day) value,
    ];

DayPlan _own(String title) => (kind: PlanKind.appointment, title: title);

DecorIdeas _ideas({
  DutyRoster? roster,
  Map<String, DayPlan> plans = const {},
  Map<String, String> friends = const {},
}) => DecorIdeas(
  roster: roster,
  plansOn: _plans(plans),
  friendOffOn: (day) => {
    for (final MapEntry(key: date, value: name) in friends.entries)
      dutyDate(date): name,
  }[day],
);

List<String> _on(DecorIdeas ideas, String date) => [
  for (final (:item, :reason) in ideas.on(dutyDate(date)))
    '${item.name}: $reason',
];

void main() {
  group('ideas', () {
    test('come from the duty of the day', () {
      final ideas = _ideas(roster: _roster);
      expect(_on(ideas, '2026-12-07'), ['콩이: 이브닝 날']);
      expect(_on(ideas, '2026-12-10'), ['꿀잠 달: 나이트 회복일', '여행 가방: 4연오프 시작']);
      expect(_on(ideas, '2026-12-11'), isEmpty);
      expect(_on(ideas, '2026-12-14'), ['콩이: 데이 날']);
      // Nothing is known of that day.
      expect(_on(ideas, '2026-12-15'), isEmpty);
    });

    test('do not say a break starts where the roster does', () {
      final ideas = _ideas(roster: dutyRoster('2026-12-01', 'O O O D'));
      expect(_on(ideas, '2026-12-01'), ['여행 가방: 3연오프']);
    });

    test('come from what else is on, in the words of it', () {
      final ideas = _ideas(
        roster: _roster,
        plans: {
          '2026-12-11': _own('치과'),
          '2026-12-12': (kind: PlanKind.event, title: '겨울 중환자간호 세미나'),
          '2026-12-13': (kind: PlanKind.deadline, title: '학회 신청 마감'),
        },
        friends: {'2026-12-12': '박지우', '2026-12-14': '김서연'},
      );
      expect(_on(ideas, '2026-12-11'), ['치아: 치과']);
      expect(_on(ideas, '2026-12-12'), [
        '책: 겨울 중환자간호 세미나',
        '하트: 박지우님과 같이 쉬는 날',
      ]);
      expect(_on(ideas, '2026-12-13'), isEmpty);
      // Whoever works that day does not have it off together with anybody.
      expect(_on(ideas, '2026-12-14'), ['콩이: 데이 날']);
    });

    test('know the holidays, and what follows from applying', () {
      final ideas = _ideas(
        plans: {
          '2026-12-16': (kind: PlanKind.interview, title: '가람대학교병원 면접'),
          '2027-01-04': (kind: PlanKind.firstDay, title: '첫 출근'),
        },
      );
      expect(_on(ideas, '2026-12-25'), ['선물: 성탄절', '트리: 성탄절']);
      expect(_on(ideas, '2027-01-01'), ['해돋이: 신정']);
      expect(_on(ideas, '2026-12-16'), ['별: 가람대학교병원 면접']);
      expect(_on(ideas, '2027-01-04'), ['청진기: 첫 출근']);
    });

    test('are filled up with what is used most', () {
      final day = dutyDate('2026-12-10');
      final ideas = _ideas(roster: _roster).on(day);
      expect(DecorIdeas.offered(ideas, day).map((item) => item.name), [
        '꿀잠 달',
        '여행 가방',
        '콩이',
        '하트',
        '별',
        '커피',
        '케이크',
        '눈사람',
        '코코아',
      ]);
      expect(DecorIdeas.reasonsOf(ideas), '나이트 회복일 · 4연오프 시작');
      expect(DecorIdeas.reasonsOf(const []), isNull);
    });

    test('and with the season', () {
      List<String> offered(String day) => [
        for (final item in DecorIdeas.offered(const [], dutyDate(day)).skip(6))
          item.name,
      ];
      expect(offered('2027-04-03'), ['봄 콩이', '벚꽃', '튤립']);
      expect(offered('2027-07-03'), ['여름 콩이', '수박', '아이스바']);
      expect(offered('2027-10-03'), ['가을 콩이', '단풍잎', '호박']);
      expect(offered('2027-01-03'), ['눈사람', '코코아', '손모아장갑']);
    });

    test('know what the season is for', () {
      final ideas = _ideas(
        plans: {
          '2027-04-04': _own('벚꽃 구경'),
          '2027-05-09': _own('한강 피크닉'),
          '2027-10-23': _own('내장산 단풍'),
          '2027-07-31': _own('속초 바다'),
        },
      );
      expect(_on(ideas, '2027-04-04'), ['벚꽃: 벚꽃 구경']);
      expect(_on(ideas, '2027-05-09'), ['소풍 바구니: 한강 피크닉']);
      expect(_on(ideas, '2027-10-23'), ['단풍잎: 내장산 단풍']);
      expect(_on(ideas, '2027-07-31'), ['조개: 속초 바다']);
      expect(_on(ideas, '2027-09-15'), ['송편: 추석']);
    });
  });

  group('a whole month', () {
    test('has its own days marked, and long breaks taped', () {
      final (:items, :tapes) = _ideas(
        roster: _roster,
        plans: {'2026-12-22': _own('팀 송년회')},
      ).forMonth(dutyDate('2026-12-01'), const Decor());
      expect(items, {
        dutyDate('2026-12-10'): DecorItem.moon,
        dutyDate('2026-12-22'): DecorItem.party,
        dutyDate('2026-12-25'): DecorItem.gift,
      });
      // From Thursday to the end of its week.
      expect(tapes, {
        dutyDate('2026-12-10'): const DecorTape(patternCode: 'stripe', days: 3),
      });
    });

    test('keeps what is there already', () {
      final (:items, :tapes) = _ideas(roster: _roster).forMonth(
        dutyDate('2026-12-01'),
        Decor(
          items: {dutyDate('2026-12-10'): 'heart'},
          tapes: {
            dutyDate('2026-12-12'): const DecorTape(
              patternCode: 'dot',
              days: 1,
            ),
          },
        ),
      );
      expect(items.keys, [dutyDate('2026-12-25')]);
      expect(tapes, isEmpty);
    });
  });

  group('a new tape', () {
    test('is as long as the same duty goes on', () {
      final ideas = _ideas(roster: _roster);
      int from(String date) => ideas.tapeLength(dutyDate(date), const Decor());
      expect(from('2026-12-07'), 1);
      expect(from('2026-12-08'), 2);
      expect(from('2026-12-10'), 3);
      expect(from('2026-12-21'), 1);
    });

    test('or as long as an appointment of several days', () {
      final trip = _own('강릉 여행');
      final ideas = _ideas(
        plans: {
          '2026-12-21': trip,
          '2026-12-22': trip,
          '2026-12-23': trip,
          '2026-12-24': _own('치과'),
        },
      );
      expect(ideas.tapeLength(dutyDate('2026-12-21'), const Decor()), 3);
      expect(
        ideas.tapeLength(
          dutyDate('2026-12-21'),
          Decor(
            tapes: {
              dutyDate('2026-12-23'): const DecorTape(
                patternCode: 'dot',
                days: 1,
              ),
            },
          ),
        ),
        2,
      );
    });
  });

  group('a living item', () {
    test('does what the duty of its day is about', () {
      ItemPose on(String date) => ItemPoses.onRoster(dutyDate(date), _roster);
      expect(on('2026-12-07'), ItemPose.evening);
      expect(on('2026-12-08'), ItemPose.night);
      // The morning after a night goes to sleep.
      expect(on('2026-12-10'), ItemPose.sleep);
      expect(on('2026-12-11'), ItemPose.free);
      expect(on('2026-12-14'), ItemPose.day);
      expect(on('2026-12-30'), ItemPose.free);
    });

    test('rests on a sick leave, and travels on any other', () {
      final roster = dutyRoster(
        '2026-12-07',
        'V sk sl c T',
        types: [
          const DutyType(id: 'c', letter: '콜', name: '온콜', kind: DutyKind.call),
        ],
      );
      expect(
        [
          for (var i = 0; i < 5; i++)
            ItemPoses.onRoster(
              DutyRoster.dayAfter(dutyDate('2026-12-07'), i),
              roster,
            ),
        ],
        [
          ItemPose.trip,
          ItemPose.sleep,
          ItemPose.sleep,
          ItemPose.call,
          ItemPose.study,
        ],
      );
    });

    test('goes by the plans of people without a roster', () {
      final plans = _plans({
        '2026-12-07': _own('성인간호학 시험'),
        '2026-12-08': _own('병원 실습'),
        '2026-12-09': (kind: PlanKind.deadline, title: '신청 마감'),
        '2026-12-10': (kind: PlanKind.event, title: '채용 설명회'),
        '2026-12-11': _own('제주 여행'),
        '2026-12-14': (kind: PlanKind.result, title: '최종 발표'),
        '2026-12-15': (kind: PlanKind.interview, title: '면접'),
      });
      ItemPose on(String date) => ItemPoses.onPlans(dutyDate(date), plans);
      // The night before an exam.
      expect(on('2026-12-06'), ItemPose.night);
      expect(on('2026-12-07'), ItemPose.study);
      expect(on('2026-12-08'), ItemPose.day);
      expect(on('2026-12-09'), ItemPose.call);
      expect(on('2026-12-10'), ItemPose.evening);
      expect(on('2026-12-11'), ItemPose.trip);
      expect(on('2026-12-12'), ItemPose.free);
      expect(on('2026-12-14'), ItemPose.call);
      expect(on('2026-12-15'), ItemPose.day);
      expect(on('2026-12-16'), ItemPose.study);
      expect(on('2026-12-25'), ItemPose.sleep);
    });
  });
}
