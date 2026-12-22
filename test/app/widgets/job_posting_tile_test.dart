import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/job_posting_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(WidgetTester tester, JobPosting job) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: JobPostingTile(job: job, onTap: () {}, onBookmarkTap: () {}),
      ),
    ),
  );

  testWidgets('a nearby posting says how far it is beside its deadline', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(
      tester,
      const JobPosting(
        id: 1,
        title: '병동 간호사',
        companyName: '서울병원',
        distanceKm: 1.2,
      ),
    );

    expect(find.text('1.2km'), findsOneWidget);
    // A screen reader hears it in words.
    expect(find.semantics.byLabel(RegExp('현재 위치에서 1점2킬로미터')), findsOne);
    // On the deadline's line, above the company.
    expect(
      tester.getCenter(find.text('1.2km')).dy,
      lessThan(tester.getTopLeft(find.text('서울병원')).dy),
    );
    semantics.dispose();
  });

  testWidgets('a posting listed without the phone place has no distance', (
    tester,
  ) async {
    await show(tester, const JobPosting(id: 2, title: '병동 간호사'));

    expect(find.byIcon(Icons.near_me_rounded), findsNothing);
  });
}
