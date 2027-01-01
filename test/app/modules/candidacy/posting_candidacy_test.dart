import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_track.dart';
import 'package:duty_it/app/modules/candidacy/widgets/posting_candidacy.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:duty_it/app/modules/job/views/job_detail_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/candidacy_space.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_url_launcher.dart';
import '../../../helpers/job_line.dart';
import '../../../helpers/shown_text.dart';

class _Detail extends JobDetailViewController {
  _Detail(JobPosting job) {
    jobRx = job.obs;
  }

  @override
  // The fixture gives the posting without a route or Firebase.
  // ignore: must_call_super
  void onInit() {}
}

final _gana = postingOf(1, '가나대학교병원');
final _schedule = scheduleOf(
  documents: daysFrom('2027-01-08'),
  interview: daysFrom('2027-01-14', '2027-01-15'),
);

void main() {
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 29, 3));
  tearDown(() {
    JobPostingX.clock = DateTime.now;
    closeDutySpace();
  });

  Future<(DutySpaceFixture, _Detail)> open(
    WidgetTester tester,
    JobPosting posting, {
    double textScale = 1,
  }) async {
    FakeUrlLauncher.install();
    final duty = await openCandidacies(tester);
    final detail = _Detail(posting);
    await pumpDutyPage(
      tester,
      JobDetailView(controller: detail),
      size: const Size(480, 2600),
      textScale: textScale,
    );
    return (duty, detail);
  }

  testWidgets('says that they get ready, then that they applied', (
    tester,
  ) async {
    final (duty, _) = await open(tester, _gana);
    expect(find.text('지원 일정'), findsOneWidget);
    // No day is known of, so there is nothing to draw.
    expect(find.byType(CandidacyTrack), findsNothing);
    expect(findTextContaining('고르면 마감부터'), findsOneWidget);

    await tester.tap(find.text('준비 중'));
    await tester.pumpAndSettle();
    expect(duty.book.candidacies.value[1]!.hasApplied, isFalse);
    expect(find.byType(CandidacyTrack), findsOneWidget);
    expect(find.textContaining('마감 7일 뒤', findRichText: true), findsOneWidget);
    expect(findTextContaining('마감 날이 캘린더에 보여요'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));

    await tester.tap(find.text('지원했어요'));
    await tester.pumpAndSettle();
    expect(duty.book.candidacies.value[1]!.appliedOn, dutyDate('2026-12-29'));
    expect(
      find.textContaining('서류 발표를 기다려요', findRichText: true),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 8));

    await tester.tap(find.textContaining('서류 발표를 기다려요', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.byType(CandidacySheet), findsOneWidget);
    expect(find.text('공고 보기'), findsNothing);
  });

  testWidgets('shows the days of the posting before anything is said', (
    tester,
  ) async {
    final (duty, _) = await open(
      tester,
      _gana.copyWith(selectionSchedule: _schedule),
    );
    expect(find.byType(CandidacyTrack), findsOneWidget);
    expect(find.text('1/14–15'), findsOneWidget);
    expect(duty.book.candidacies.value, isEmpty);

    // They are for reading only.
    await tester.tap(find.text('1/14–15'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byType(CandidacySheet), findsNothing);
  });

  testWidgets('a posting that is over can only have been applied for', (
    tester,
  ) async {
    final (duty, _) = await open(
      tester,
      postingOf(1, '가나대학교병원', until: '2026-12-24'),
    );
    expect(find.text('준비 중'), findsNothing);
    await tester.tap(find.text('지원했어요'));
    await tester.pumpAndSettle();
    // Not today: there was no applying any more.
    expect(duty.book.candidacies.value[1]!.appliedOn, dutyDate('2026-12-24'));
    expect(find.text('준비 중'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
  });

  testWidgets('asks once they come back from where one applies', (
    tester,
  ) async {
    final (duty, detail) = await open(tester, _gana);
    expect(find.byType(AppliedQuestion), findsNothing);

    await detail.openPostingUrl();
    await tester.pumpAndSettle();
    expect(find.text('지원하고 오셨어요?'), findsOneWidget);
    await tester.tap(find.text('아직이에요'));
    await tester.pumpAndSettle();
    expect(find.byType(AppliedQuestion), findsNothing);
    expect(duty.book.candidacies.value, isEmpty);

    await detail.openPostingUrl();
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AppliedQuestion),
        matching: find.text('지원했어요'),
      ),
    );
    await tester.pumpAndSettle();
    expect(duty.book.candidacies.value[1]!.hasApplied, isTrue);
    expect(find.byType(AppliedQuestion), findsNothing);
    await tester.pump(const Duration(seconds: 8));

    // There is nothing left to ask.
    await detail.openPostingUrl();
    await tester.pumpAndSettle();
    expect(find.byType(AppliedQuestion), findsNothing);
  });

  testWidgets('has room for large text', (tester) async {
    final (_, detail) = await open(
      tester,
      _gana.copyWith(selectionSchedule: _schedule),
      textScale: 2,
    );
    detail.asksIfApplied.value = true;
    await tester.pumpAndSettle();
    expect(find.byType(AppliedQuestion), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
