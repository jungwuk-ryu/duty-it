import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const job = JobPosting(id: 1, postingUrl: 'https://example.com/jobs/1');

  Future<void> pump(
    WidgetTester tester,
    JobPosting job, {
    bool takesWork24 = false,
    VoidCallback? onOpenPosting,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        bottomNavigationBar: JobDetailBottomBar(
          job: job,
          takesWork24: takesWork24,
          onBookmarkTap: () {},
          onOpenPosting: onOpenPosting ?? () {},
        ),
      ),
    ),
  );

  testWidgets('the button says where it leads', (tester) async {
    for (final (source, takesWork24, label) in [
      (JobSourceType.work24, true, '고용24에서 지원하기'),
      // Applications go to the employer; Work24 only has the posting.
      (JobSourceType.work24, false, '고용24에서 공고 보기'),
      (JobSourceType.alio, false, '잡알리오에서 공고 보기'),
      (JobSourceType.saramin, false, '사람인에서 공고 보기'),
      (JobSourceType.hospital, false, '병원 채용 페이지 보기'),
      (JobSourceType.unknown, false, '공고 원문 보기'),
    ]) {
      await pump(
        tester,
        job.copyWith(sourceType: source, wantedAuthNo: 'K000000000000001'),
        takesWork24: takesWork24,
      );
      expect(find.text(label), findsOneWidget, reason: '$source');
    }
  });

  testWidgets('a posting without a link has nowhere to lead', (tester) async {
    var opened = 0;
    await pump(tester, const JobPosting(id: 1), onOpenPosting: () => opened++);
    await tester.tap(find.text('공고 링크가 없어요'));
    expect(opened, 0);

    await pump(tester, job, onOpenPosting: () => opened++);
    await tester.tap(find.byIcon(Icons.open_in_new_rounded));
    expect(opened, 1);
  });
}
