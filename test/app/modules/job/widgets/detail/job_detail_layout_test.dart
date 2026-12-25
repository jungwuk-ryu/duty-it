import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/job_source_type.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_footer.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_media.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  test('only pictures among attachments are shown as one', () {
    expect(JobDetailMedia.isImage('https://example.com/poster.JPG'), isTrue);
    expect(JobDetailMedia.isImage('https://example.com/a.webp?v=2'), isTrue);
    expect(JobDetailMedia.isImage('https://example.com/form.hwp'), isFalse);
    expect(JobDetailMedia.isImage('poster.png'), isFalse);
    expect(JobDetailMedia.isImage(null), isFalse);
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
    // It keeps to its own height where the page leaves it more room.
    expect(tester.getSize(footerBackground).height, lessThan(120));
  });

  testWidgets('the footer stacks up where large text leaves no room', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(3)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: 320,
                child: JobDetailFooter(sourceType: JobSourceType.hospital),
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    final source = tester.getRect(find.text('병원 채용 페이지'));
    final notice = tester.getRect(find.textContaining('병원 채용 페이지에 올라온'));
    expect(notice.top, greaterThan(source.bottom));
    expect(notice.width, greaterThan(200));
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
}
