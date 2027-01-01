import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_draft.dart';
import 'package:duty_it/app/core/plans/plan_words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';

/// A Tuesday.
final _today = dutyDate('2026-12-08');

PlanDraft _on(String iso) => PlanDraft.on(dutyDate(iso), today: _today);

/// `디너 | 12월 24일 (목) | 저녁 7시`.
String _said(Plan plan) => [
  plan.title,
  PlanWords.days(plan, today: _today),
  PlanWords.hours(plan),
].join(' | ');

void main() {
  test('begins with the day it was opened for, all of it', () {
    final draft = _on('2026-12-20');
    expect(_said(draft.plan()), ' | 12월 20일 (일) | 하루 종일');
    expect(_said(draft.write('송년회').plan()), '송년회 | 12월 20일 (일) | 하루 종일');
  });

  test('takes over what the words say', () {
    expect(
      _said(_on('2026-12-20').write('24일 저녁 7시 디너').plan()),
      '디너 | 12월 24일 (목) | 저녁 7시',
    );
    expect(
      _said(_on('2026-12-20').write('1월 8일 부산 1박 2일').plan()),
      '부산 | 2027년 1월 8일 (금) – 9일 (토) | 1박 2일',
    );
  });

  group('what was picked by hand', () {
    test('stays while the name is typed', () {
      final draft = _on('2026-12-20')
          .write('저녁 7시 디')
          .onDay(dutyDate('2026-12-22'))
          .at(20 * 60)
          .lasting(1)
          .write('저녁 7시 디너');
      expect(
        _said(draft.plan()),
        '디너 | 12월 22일 (화) – 23일 (수) | 1박 2일 · 저녁 8시부터',
      );
    });

    test('makes way for what is typed anew, each for itself', () {
      final picked = _on('2026-12-20')
          .onDay(dutyDate('2026-12-22'))
          .at(20 * 60)
          .lasting(1);
      expect(
        _said(picked.write('24일 디너').plan()),
        '디너 | 12월 24일 (목) – 25일 (금) | 1박 2일 · 저녁 8시부터',
      );
      expect(
        _said(picked.write('낮 2시 영화').plan()),
        '영화 | 12월 22일 (화) – 23일 (수) | 1박 2일 · 오후 2시부터',
      );
      expect(
        _said(picked.write('종일 집').plan()),
        '집 | 12월 22일 (화) – 23일 (수) | 1박 2일',
      );
      expect(
        _said(picked.write('2박 3일 제주').plan()),
        '제주 | 12월 22일 (화) – 24일 (목) | 2박 3일 · 저녁 8시부터',
      );
    });

    test('is not undone by taking words away', () {
      final draft = _on('2026-12-20')
          .write('24일 저녁 7시 디너')
          .onDay(dutyDate('2026-12-26'))
          .at(null)
          .write('디너');
      expect(_said(draft.plan()), '디너 | 12월 26일 (토) | 하루 종일');
    });

    test('is a time without the end that was typed', () {
      final draft = _on('2026-12-20').write('저녁 7시부터 9시 디너');
      expect(_said(draft.plan()), '디너 | 12월 20일 (일) | 저녁 7시 – 밤 9시');
      expect(_said(draft.at(18 * 60).plan()), '디너 | 12월 20일 (일) | 저녁 6시');
    });

    test('goes on for no less than a day and no more than two weeks', () {
      expect(_on('2026-12-20').lasting(-1).plan().nights, 0);
      expect(_on('2026-12-20').lasting(20).plan().nights, 14);
    });
  });

  group('after midnight', () {
    test('it is on the next day', () {
      expect(
        _said(_on('2026-12-20').write('24일 밤 12시 마중').plan()),
        '마중 | 12월 25일 (금) | 0시',
      );
      expect(
        _said(_on('2026-12-20').write('24일 밤 11시부터 1시 심야 영화').plan()),
        '심야 영화 | 12월 24일 (목) | 밤 11시 – 새벽 1시',
      );
    });

    test('the last of several days stays', () {
      final plan = _on('2026-12-20').write('24일 밤 12시 1박 2일 여행').plan();
      expect(_said(plan), '여행 | 12월 25일 (금) | 0시');
    });
  });

  group('an hour of either half of the day', () {
    final draft = _on('2026-12-20').write('8시 모임');

    test('is offered in the other one', () {
      expect(draft.plan().start, 8 * 60);
      expect(draft.otherHalf, 20 * 60);
      expect(draft.at(9 * 60).otherHalf, isNull);
      expect(_on('2026-12-20').write('저녁 8시 모임').otherHalf, isNull);
    });

    test('is in the one that can be meant', () {
      bool morning(Plan plan) => plan.start! < 12 * 60;
      bool evening(Plan plan) => plan.start! >= 12 * 60;
      expect(draft.plan(collides: morning).start, 20 * 60);
      expect(draft.plan(collides: evening).start, 8 * 60);
      expect(draft.plan(collides: (_) => true).start, 8 * 60);
      expect(
        draft.at(8 * 60).plan(collides: morning).start,
        8 * 60,
        reason: 'what was picked is meant',
      );
    });
  });

  test('changes a plan from what it is', () {
    final plan = Plan(
      title: '동기 모임',
      day: dutyDate('2026-12-24'),
      start: 19 * 60,
      end: 21 * 60,
    );
    final draft = PlanDraft.of(plan, today: _today);
    expect(draft.plan(), plan);
    expect(
      _said(draft.write('동기 송년회').plan()),
      '동기 송년회 | 12월 24일 (목) | 저녁 7시 – 밤 9시',
    );
    expect(
      _said(draft.write('26일 동기 모임').plan()),
      '동기 모임 | 12월 26일 (토) | 저녁 7시 – 밤 9시',
    );
  });

  test('says that it is put in once', () {
    expect(_on('2026-12-20').write('매주 수요일 7시 요가').repeats, isTrue);
    expect(_on('2026-12-20').write('수요일 7시 요가').repeats, isFalse);
  });

  group('a plan', () {
    test('is over an hour after it begins, or with its last day', () {
      final day = dutyDate('2026-12-24');
      DateTime until({int nights = 0, int? start, int? end}) => Plan(
        title: 'x',
        day: day,
        nights: nights,
        start: start,
        end: end,
      ).until;
      expect(until(), dutyDate('2026-12-25'));
      expect(until(start: 19 * 60), dutyTime('2026-12-24 20:00'));
      expect(until(start: 23 * 60, end: 25 * 60), dutyTime('2026-12-25 01:00'));
      expect(until(nights: 2), dutyDate('2026-12-27'));
      expect(until(nights: 2, start: 9 * 60), dutyDate('2026-12-27'));
      expect(
        until(nights: 2, start: 9 * 60, end: 18 * 60),
        dutyTime('2026-12-26 18:00'),
      );
    });

    test('is the same after it was kept', () {
      for (final plan in [
        Plan(title: '여행', day: _today, nights: 2),
        Plan(title: '영화', day: _today, start: 0, end: 90),
      ]) {
        expect(Plan.fromValue(plan.toValue()), plan);
      }
      expect(Plan.fromValue({'title': '', 'day': '2026-12-08'}), isNull);
      expect(Plan.fromValue({'title': '여행', 'day': 'x'}), isNull);
      expect(Plan.fromValue({'title': '여행'}), isNull);
    });
  });

  test('says the hours as people do', () {
    expect(
      [
        for (final minute in [
          0,
          30,
          5 * 60,
          6 * 60,
          9 * 60 + 30,
          12 * 60,
          13 * 60,
          18 * 60,
          21 * 60,
          23 * 60 + 5,
          25 * 60,
        ])
          PlanWords.clock(minute),
      ],
      [
        '0시',
        '0시 30분',
        '새벽 5시',
        '오전 6시',
        '오전 9시 30분',
        '낮 12시',
        '오후 1시',
        '저녁 6시',
        '밤 9시',
        '밤 11시 5분',
        '새벽 1시',
      ],
    );
  });

  test('says when it is in one breath', () {
    String when(String text) =>
        PlanWords.when(_on('2026-12-20').write(text).plan());
    expect(when('24일 저녁 7시 디너'), '12월 24일 저녁 7시');
    expect(when('24일 생일'), '12월 24일');
    expect(when('12월 30일부터 1월 2일까지 휴가'), '12월 30일–1월 2일');
  });
}
