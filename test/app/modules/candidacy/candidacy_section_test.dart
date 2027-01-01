import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_section.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_track.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/candidacy_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/job_line.dart';
import '../../../helpers/shown_text.dart';

final _gana = postingOf(
  1,
  '가나대학교병원',
  until: '2026-12-24',
  schedule: scheduleOf(
    documents: daysFrom('2027-01-08'),
    interview: daysFrom('2027-01-14'),
    last: daysFrom('2027-01-22'),
  ),
);
final _garam = postingOf(
  2,
  '가람대학교병원',
  schedule: scheduleOf(interview: daysFrom('2027-01-14', '2027-01-15')),
);

void main() {
  tearDown(closeDutySpace);

  Future<DutySpaceFixture> open(
    WidgetTester tester, {
    List<JobPosting> applied = const [],
    List<JobPosting> preparing = const [],
    double textScale = 1,
    String? uid = 'A',
    bool letsAlarmsIn = true,
  }) async {
    final duty = await openCandidacies(
      tester,
      applied: applied,
      preparing: preparing,
      uid: uid,
      letsAlarmsIn: letsAlarmsIn,
    );
    await pumpDutyPage(
      tester,
      const SingleChildScrollView(child: CandidacySection()),
      size: const Size(480, 2200),
      textScale: textScale,
    );
    return duty;
  }

  testWidgets('there is nothing to see without an application', (tester) async {
    await open(tester);

    expect(find.text('지원 일정'), findsNothing);
    expect(tester.getSize(find.byType(CandidacySection)).height, 0);
  });

  testWidgets('tells of each place what comes next and the whole way', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await open(tester, applied: [_gana], preparing: [_garam]);

    expect(find.text('2곳'), findsOneWidget);
    // The deadline is closer than the results.
    expect(
      tester.getTopLeft(find.text('가람대학교병원')).dy,
      lessThan(tester.getTopLeft(find.text('가나대학교병원')).dy),
    );
    expect(find.text('마감 7일 뒤'), findsOneWidget);
    expect(find.text('서류 발표 10일 뒤'), findsOneWidget);
    expect(find.text('1/14–15'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('지원 12월 20일 .*, 서류 발표 1월 8일 .*, 면접 1월 14일 .*, 최종 발표 1월 22일'),
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp('서류 발표 아직 몰라요, 면접 1월 14–15일')),
      findsOneWidget,
    );
    semantics.dispose();
  });

  testWidgets('one tap says that they applied, another takes it back', (
    tester,
  ) async {
    final duty = await open(tester, preparing: [_garam]);
    Candidacy garam() => duty.book.candidacies.value[2]!;

    await tester.tap(find.text('지원했어요'));
    await tester.pumpAndSettle();
    expect(garam().appliedOn, dutyDate('2026-12-29'));
    expect(find.text('면접 16일 뒤'), findsOneWidget);
    expect(find.text('지원했어요'), findsNothing);
    expect(
      findTextContaining('가람대학교병원에 지원했어요. 발표와 면접 때 알려드릴게요'),
      findsOneWidget,
    );

    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(garam().hasApplied, isFalse);
    expect(find.text('지원했어요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
  });

  for (final (why, uid, letsAlarmsIn, words) in [
    ('the phone lets none in', 'A', false, '알림은 기기 설정에서 허용하면 와요'),
    ('nobody is signed in', null, true, '발표와 면접 날이 캘린더에 보여요'),
  ]) {
    testWidgets('promises no alarms where $why', (tester) async {
      await open(
        tester,
        preparing: [_garam],
        uid: uid,
        letsAlarmsIn: letsAlarmsIn,
      );
      await tester.tap(find.text('지원했어요'));
      await tester.pumpAndSettle();
      expect(findTextContaining(words), findsOneWidget);
      await tester.pump(const Duration(seconds: 8));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('warns of interviews on one day, and who has another', (
    tester,
  ) async {
    final duty = await open(tester, applied: [_gana, _garam]);

    // They may well be asked for the 15th over there.
    expect(findText('1월 14일 면접이 겹칠 수 있어요'), findsOneWidget);
    expect(findText('가람대학교병원은 15일에도 면접이 있어요'), findsOneWidget);

    final candidacy = duty.book.candidacies.value[2]!;
    duty.book.save(
      candidacy.on(
        SelectionStep.interview,
        daysFrom('2027-01-14'),
        isOwn: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(findText('1월 14일 면접이 겹쳐요'), findsOneWidget);
    expect(findText('가나대학교병원, 가람대학교병원'), findsOneWidget);
  });

  testWidgets('a long list shows what comes first, and the rest on a tap', (
    tester,
  ) async {
    await open(
      tester,
      applied: [
        for (var i = 1; i <= 6; i++)
          postingOf(
            i,
            '이음$i병원',
            schedule: scheduleOf(documents: daysFrom('2027-01-0$i')),
          ),
      ],
    );
    expect(find.byType(CandidacyTrack), findsNWidgets(3));
    expect(find.text('이음4병원'), findsNothing);

    await tester.tap(find.text('3곳 더 보기'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidacyTrack), findsNWidgets(6));
    expect(find.textContaining('더 보기'), findsNothing);
  });

  testWidgets('two postings of one place go by their titles as well', (
    tester,
  ) async {
    await open(
      tester,
      applied: [
        postingOf(1, '이음병원', title: '병동 간호사 모집'),
        postingOf(2, '이음병원', title: '수술실 간호사 모집'),
        _gana.copyWith(id: 3),
      ],
    );
    expect(find.text('병동 간호사 모집'), findsOneWidget);
    expect(find.text('수술실 간호사 모집'), findsOneWidget);
    expect(find.text(_gana.title), findsNothing);
  });

  testWidgets('a tap opens the application, also with large text', (
    tester,
  ) async {
    await open(tester, applied: [_gana], textScale: 2);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('가나대학교병원'));
    await tester.pumpAndSettle();
    expect(find.byType(CandidacySheet), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
