import 'dart:async';

import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/candidacy_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/job_line.dart';
import '../../../helpers/shown_text.dart';

const _document = SelectionStep.documentResult;
const _interview = SelectionStep.interview;

final _gana = postingOf(
  1,
  '가나대학교병원',
  until: '2026-12-24',
  schedule: scheduleOf(
    documents: daysFrom('2027-01-08'),
    interview: daysFrom('2027-01-14', '2027-01-15'),
  ),
);

void main() {
  tearDown(closeDutySpace);

  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    JobPosting? posting,
    List<JobPosting> others = const [],
    bool hasApplied = true,
    String? uid = 'A',
    bool isOffered = true,
    bool letsAlarmsIn = true,
    bool isOverPosting = false,
    Future<void> Function(DutySpaceFixture)? before,
  }) async {
    final its = posting ?? _gana;
    final duty = await openCandidacies(
      tester,
      applied: [if (hasApplied) its, ...others],
      preparing: [if (!hasApplied) its],
      uid: uid,
      isOffered: isOffered,
      letsAlarmsIn: letsAlarmsIn,
    );
    await before?.call(duty);
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => unawaited(
            CandidacySheet.show(context, its.id, isOverPosting: isOverPosting),
          ),
          child: const Text('열기'),
        ),
      ),
      size: const Size(480, 1400),
      routes: [
        GetPage<void>(
          name: Routes.JOB_DETAIL,
          page: () => const Scaffold(body: Text('공고 화면')),
        ),
        GetPage<void>(
          name: Routes.LOGIN,
          page: () => const Scaffold(body: Text('로그인 화면')),
        ),
      ],
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    return duty;
  }

  Candidacy of(DutySpaceFixture duty, [int id = 1]) =>
      duty.book.candidacies.value[id]!;

  /// The button with the day of the stop called [name].
  Finder dayOf(String name) =>
      find.bySemanticsLabel(RegExp('^${RegExp.escape(name)} (\\d+월|날짜 넣기)'));

  testWidgets('tells where each day comes from', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);

    expect(find.text('가나대학교병원'), findsOneWidget);
    expect(findText('9일 전'), findsOneWidget);
    expect(findText('공고에서 읽었어요'), findsNWidgets(2));
    expect(findText('공고에서 아직 못 찾았어요'), findsOneWidget);
    expect(find.text('1월 14–15일'), findsOneWidget);
    expect(find.textContaining('10일 뒤', findRichText: true), findsOneWidget);
    expect(dayOf('최종 발표'), findsOneWidget);
    // Nobody looks after a posting that is over.
    expect(findTextContaining('모집이 끝난 공고라'), findsOneWidget);
    expect(find.text('공고 원문 열기'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('puts in a day by hand, and goes back to the posting’s', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final duty = await open(tester);

    await tester.tap(dayOf('면접'));
    await tester.pumpAndSettle();
    expect(find.text('가나대학교병원 면접'), findsOneWidget);
    expect(find.text('2027년 1월'), findsOneWidget);
    await tester.tap(find.text('15').last);
    await tester.pumpAndSettle();
    expect(find.byType(DayPickSheet), findsNothing);
    expect(of(duty).schedule[_interview], daysFrom('2027-01-15'));
    expect(of(duty).sourceOf(_interview), DaysSource.own);
    expect(findText('직접 넣었어요 · 공고에는 1/14–15'), findsOneWidget);

    await tester.tap(dayOf('면접'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('공고 날짜로 (1/14–15)'));
    await tester.pumpAndSettle();
    expect(of(duty).sourceOf(_interview), DaysSource.posting);
    expect(of(duty).schedule[_interview], daysFrom('2027-01-14', '2027-01-15'));

    // A day the posting has wrong is kept out for good.
    await tester.tap(dayOf('면접'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('아직 몰라요'));
    await tester.pumpAndSettle();
    expect(of(duty).sourceOf(_interview), DaysSource.cleared);
    expect(findText('비워 뒀어요 · 공고에는 1/14–15'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a day nobody named is only taken out again', (tester) async {
    final semantics = tester.ensureSemantics();
    final duty = await open(tester);
    await tester.tap(dayOf('최종 발표'));
    await tester.pumpAndSettle();
    // Begins at the day before it.
    expect(find.text('2027년 1월'), findsOneWidget);
    expect(find.text('아직 몰라요'), findsNothing);
    await tester.tap(find.text('22').last);
    await tester.pumpAndSettle();
    expect(of(duty).sourceOf(SelectionStep.finalResult), DaysSource.own);

    await tester.tap(dayOf('최종 발표'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('아직 몰라요'));
    await tester.pumpAndSettle();
    // The posting may still name one.
    expect(of(duty).sourceOf(SelectionStep.finalResult), DaysSource.open);
    semantics.dispose();
  });

  testWidgets('shows the other interviews while a day is picked', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      others: [
        postingOf(
          2,
          '이음종합병원',
          schedule: scheduleOf(interview: daysFrom('2027-01-14')),
        ),
      ],
    );
    expect(findText('이 기간에 이음종합병원 면접도 있어요'), findsOneWidget);

    await tester.tap(dayOf('면접'));
    await tester.pumpAndSettle();
    expect(findText('점은 다른 곳 면접이에요'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('14일.*이음종합병원 면접')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a nurse sees the duty of the interview’s day', (tester) async {
    await open(
      tester,
      posting: _gana.copyWith(
        selectionSchedule: scheduleOf(interview: daysFrom('2027-01-14')),
      ),
      before: (duty) async {
        duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
        duty.fill('2027-01-14', 'N');
        await tester.pump();
      },
    );
    expect(findText('이날은 나이트예요'), findsOneWidget);
  });

  testWidgets('changes the day they applied, and whether they did', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final duty = await open(tester);
    await tester.tap(dayOf('지원한 날'));
    await tester.pumpAndSettle();
    // Nobody applied tomorrow.
    await tester.tap(find.text('30').last);
    await tester.pumpAndSettle();
    expect(find.byType(DayPickSheet), findsOneWidget);
    await tester.tap(find.text('22').last);
    await tester.pumpAndSettle();
    expect(of(duty).appliedOn, dutyDate('2026-12-22'));

    await tester.tap(find.text('준비 중'));
    await tester.pumpAndSettle();
    expect(of(duty).hasApplied, isFalse);
    expect(find.text('지원 마감'), findsOneWidget);
    expect(find.text('수험번호'), findsNothing);
    expect(find.text('발표와 면접 알림'), findsNothing);
    semantics.dispose();
  });

  testWidgets('keeps the number to look the results up by', (tester) async {
    final duty = await open(tester);
    await tester.enterText(find.byType(TextField), '2027-0381');
    await tester.pumpAndSettle();
    expect(duty.book.examNumbers.value, {1: '2027-0381'});
    expect(findText('이 폰에만 저장하고, 캘린더에 같이 보여요'), findsOneWidget);
  });

  testWidgets('turns the alarms off and on, and says what keeps them away', (
    tester,
  ) async {
    final duty = await open(tester);
    expect(findText('발표 날 아침, 면접 전날 저녁에'), findsOneWidget);
    await tester.tap(find.text('발표와 면접 알림'));
    await tester.pumpAndSettle();
    expect(of(duty).alarm, isFalse);
    expect(findText('꺼져 있어요'), findsOneWidget);
    closeDutySpace();
    await tester.pumpWidget(const SizedBox());

    await open(tester, letsAlarmsIn: false);
    expect(findText('기기 설정에서 알림을 허용해야 와요'), findsOneWidget);
  });

  testWidgets('without an account the alarms lead to the login', (
    tester,
  ) async {
    await open(tester, uid: null);
    expect(findText('로그인하면 알려드려요'), findsOneWidget);
    await tester.tap(find.text('발표와 면접 알림'));
    await tester.pumpAndSettle();
    expect(find.text('로그인 화면'), findsOneWidget);
  });

  testWidgets('says nothing of alarms where no server sends them', (
    tester,
  ) async {
    await open(tester, isOffered: false);
    expect(find.text('발표와 면접 알림'), findsNothing);
    expect(find.text('수험번호'), findsOneWidget);
  });

  testWidgets('taken off the list, it can be put back whole', (tester) async {
    final duty = await open(tester);
    duty.book.saveExamNumber(1, '2027-0381');
    final before = of(duty);
    await tester.tap(find.text('목록에서 빼기'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidacySheet), findsNothing);
    expect(duty.book.candidacies.value, isEmpty);
    expect(findText('가나대학교병원을 지원 일정에서 뺐어요'), findsOneWidget);

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(of(duty), before);
    expect(duty.book.examNumbers.value, {1: '2027-0381'});
    await tester.pump(const Duration(seconds: 8));
  });

  testWidgets('leads to the posting, unless it lies below', (tester) async {
    await open(tester);
    await tester.tap(find.text('공고 보기'));
    await tester.pumpAndSettle();
    expect(find.text('공고 화면'), findsOneWidget);
    closeDutySpace();
    await tester.pumpWidget(const SizedBox());

    await open(tester, isOverPosting: true);
    expect(find.text('공고 보기'), findsNothing);
  });

  testWidgets('tells when the posting was looked at last', (tester) async {
    await open(
      tester,
      posting: postingOf(
        1,
        '가나대학교병원',
        // Early in the day by a clock in Korea.
        checkedAt: dutyTime('2026-12-28 03:00').seoulInstant,
      ),
    );
    expect(findText('12월 28일에 공고를 다시 확인했어요.'), findsOneWidget);
    expect(find.text('공고 원문 열기'), findsNothing);
  });

  testWidgets('a place without a deadline says what it wrote instead', (
    tester,
  ) async {
    await open(
      tester,
      posting: postingOf(1, '가나대학교병원', until: null),
      hasApplied: false,
    );
    expect(find.text('지원 마감'), findsOneWidget);
    expect(findText('공고에 적힌 날이에요'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nothing is left of the first step once it is over', (
    tester,
  ) async {
    final duty = await open(tester);
    duty.now = dutyTime('2027-01-09 12:00');
    duty.book.candidacies.refresh();
    await tester.pumpAndSettle();
    expect(of(duty).isOver(_document, dutyDate('2027-01-09')), isTrue);
    expect(find.textContaining('5일 뒤', findRichText: true), findsOneWidget);
  });
}
