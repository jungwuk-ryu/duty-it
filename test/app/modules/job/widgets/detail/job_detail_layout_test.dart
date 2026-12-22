import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_footer.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_media.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_summary_card.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_tab_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tab header reserves a 48dp touch target', () {
    final delegate = JobDetailTabHeaderDelegate(
      selectedIndex: 0,
      onTap: (_) {},
      materialOpacity: 0,
    );

    expect(delegate.minExtent, 48);
    expect(delegate.maxExtent, 48);
  });

  testWidgets('media image fills the detail page width on a 392px viewport', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 392,
            child: JobDetailMedia(imageUrl: 'https://example.com/poster.png'),
          ),
        ),
      ),
    );

    final mediaImage = find.byType(CachedNetworkImage);

    expect(tester.getSize(mediaImage).width, 392);
    expect(tester.getSize(mediaImage).height, closeTo(483, 0.01));
  });

  testWidgets('media image preserves the Figma aspect ratio on other widths', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 360,
            child: JobDetailMedia(imageUrl: 'https://example.com/poster.png'),
          ),
        ),
      ),
    );

    final mediaImage = find.byType(CachedNetworkImage);

    expect(tester.getSize(mediaImage).width, 360);
    expect(tester.getSize(mediaImage).height, closeTo(443.57, 0.01));
  });

  testWidgets('tab bar fills the detail page width', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 392,
            child: JobDetailTabBar(selectedIndex: 0, onTap: (_) {}),
          ),
        ),
      ),
    );

    final tabs = find.descendant(
      of: find.byType(JobDetailTabBar),
      matching: find.byType(GestureDetector),
    );

    final bar = tester.getRect(find.byType(JobDetailTabBar));
    expect(bar.width, 392);
    expect(tabs, findsNWidgets(4));
    expect(tester.getRect(tabs.first).left, bar.left);
    expect(tester.getRect(tabs.last).right, bar.right);
    for (final tab in tabs.evaluate()) {
      expect(tester.getSize(find.byWidget(tab.widget)).width, 392 / 4);
    }
  });

  testWidgets('footer background fills the detail page width', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 392,
            child: JobDetailFooter(sourceType: JobSourceType.work24),
          ),
        ),
      ),
    );

    final footerBackground = find.byWidgetPredicate(
      (widget) => widget is Container && widget.color == AppColors.g01,
    );

    expect(tester.getSize(footerBackground).width, 392);
  });

  group('footer source credit', () {
    Future<String> pumpFooter(WidgetTester tester, JobSourceType source) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 392,
            child: JobDetailFooter(sourceType: source),
          ),
        ),
      );
      return [
        ...tester.widgetList<Text>(find.byType(Text)).map((text) => text.data),
        ...tester
            .widgetList<RichText>(find.byType(RichText))
            .map((text) => text.text.toPlainText()),
      ].join(' | ');
    }

    testWidgets('credits JOB-ALIO, not Work24', (tester) async {
      final text = await pumpFooter(tester, JobSourceType.alio);

      expect(find.byType(Image), findsNothing);
      expect(text, contains('잡알리오'));
      expect(
        text,
        contains('본 자료는 공공기관 채용정보 잡알리오(job.alio.go.kr)\n에서 제공된 정보입니다.'),
      );
      expect(text, isNot(contains('고용24')));
      expect(text, isNot(contains('정보 출처 미제공')));
    });

    testWidgets('keeps the Work24 mark and notice', (tester) async {
      final text = await pumpFooter(tester, JobSourceType.work24);

      expect(find.byType(Image), findsOneWidget);
      expect(
        text,
        contains(
          '본 자료는 고용노동부 고용24(www.work24.go.kr)\n'
          '에서 제공된 정보이며, 무단복제 및 배포를 금지합니다.',
        ),
      );
    });

    testWidgets('sends readers of a hospital\'s own posting back to it', (
      tester,
    ) async {
      final text = await pumpFooter(tester, JobSourceType.hospital);

      expect(find.byType(Image), findsNothing);
      expect(text, contains('병원 채용 페이지에 올라온 공고예요. 지원하기 전에 원문을 확인해 주세요.'));
      expect(text, isNot(contains('고용24')));
    });

    testWidgets('does not turn a missing source into a provider name', (
      tester,
    ) async {
      final text = await pumpFooter(tester, JobSourceType.unknown);

      expect(text, contains('지원 방법과 최신 모집 조건은 채용기관의 안내를 확인해 주세요.'));
      expect(text, isNot(contains('미제공에서')));
    });
  });

  testWidgets(
    'summary card keeps short label spacing without long label wrap',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 328,
              child: JobDetailSummaryCard(
                job: JobPosting(
                  id: 1,
                  careerDescription: '신입',
                  educationName: '학력무관',
                  salaryDescription: '월급 230만원',
                  location: '서울특별시 강남구',
                  employmentName: '기간의 정함이 없는 근로계약',
                ),
              ),
            ),
          ),
        ),
      );

      final shortLabelLeft = tester.getTopLeft(find.text('경력')).dx;
      final shortValueLeft = tester.getTopLeft(find.text('신입')).dx;
      expect(shortValueLeft - shortLabelLeft, 42);

      final employmentLabels = find.text('고용형태');
      expect(employmentLabels, findsNWidgets(2));
      expect(
        tester.getSize(employmentLabels.last).height,
        lessThanOrEqualTo(23),
      );
    },
  );
}
