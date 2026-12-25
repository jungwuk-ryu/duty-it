import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/job_posting_tile.dart';
import 'package:duty_it/app/widgets/job_roster_cell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/shown_text.dart';

void main() {
  // One in the afternoon in Korea.
  setUp(() => JobPostingX.clock = () => DateTime.utc(2026, 12, 22, 4));
  tearDown(() => JobPostingX.clock = DateTime.now);

  Future<void> show(
    WidgetTester tester,
    JobPosting job, {
    bool showsEmployer = true,
    double textScale = 1,
    VoidCallback? onTap,
    VoidCallback? onBookmarkTap,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Scaffold(
          body: SingleChildScrollView(
            child: JobPostingTile(
              job: job,
              showsEmployer: showsEmployer,
              onTap: onTap ?? () {},
              onBookmarkTap: onBookmarkTap ?? () {},
            ),
          ),
        ),
      ),
    ),
  );

  const ward = JobPosting(
    id: 1,
    companyName: '의료법인 한빛병원',
    title: '한빛병원 병동 간호사 모집',
    workdayWorkhrCont: '3교대',
    salaryDescription: '연봉 4,000만원 이상',
    careerDescription: '경력무관',
    workDistrict: '서울 중구',
    receiptCloseDt: '20261223',
  );

  testWidgets('a posting is told the way a roster is', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, ward);

    for (final shift in ['D', 'E', 'N']) {
      expect(find.text(shift), findsOneWidget, reason: shift);
    }
    expect(findText('한빛병원'), findsOneWidget);
    expect(findText('병동 간호사 모집'), findsOneWidget);
    expect(findText('연 4,000만원 이상'), findsOneWidget);
    expect(findText('서울 중구 · 경력무관 · 내일 마감'), findsOneWidget);
    // It is read out as one, the workplace first.
    expect(
      find.semantics.byLabel(
        RegExp(r'^한빛병원, 병동 간호사 모집, .+, 연 4,000만원 이상, 서울 중구, 경력무관, 내일 마감$'),
      ),
      findsOne,
    );
    semantics.dispose();
  });

  testWidgets('an employer that lists its own leaves its name out', (
    tester,
  ) async {
    await show(tester, ward, showsEmployer: false);
    expect(findText('한빛병원'), findsNothing);
    expect(findText('병동 간호사 모집'), findsOneWidget);
  });

  testWidgets('one without an employer leads with its title', (tester) async {
    await show(tester, ward.copyWith(companyName: ''));
    expect(findText('한빛병원 병동 간호사 모집'), findsOneWidget);
    expect(findText(''), findsNothing);
  });

  testWidgets('a nearby posting says how far it is', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, ward.copyWith(distanceKm: 1.2));

    expect(find.text('1.2km'), findsOneWidget);
    // A screen reader hears it in words.
    expect(find.semantics.byLabel(RegExp('현재 위치에서 1점2킬로미터')), findsOne);
    semantics.dispose();
  });

  testWidgets('a posting listed without the phone place has no distance', (
    tester,
  ) async {
    await show(tester, ward);
    expect(find.byIcon(Icons.near_me_rounded), findsNothing);
  });

  testWidgets('its bookmark is a button of its own', (tester) async {
    var opened = 0, saved = 0;
    await show(
      tester,
      ward,
      onTap: () => opened++,
      onBookmarkTap: () => saved++,
    );
    await tester.tap(find.byTooltip('북마크 저장'));
    expect((opened, saved), (0, 1));
    await tester.tap(findText('병동 간호사 모집'));
    expect((opened, saved), (1, 1));
  });

  testWidgets('the largest text puts the shifts above the rest', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await show(tester, ward, textScale: 3);
    expect(tester.takeException(), isNull);
    expect(
      tester.getBottomLeft(find.byType(JobRosterCell)).dy,
      lessThanOrEqualTo(tester.getTopLeft(findText('한빛병원')).dy),
    );
  });
}
