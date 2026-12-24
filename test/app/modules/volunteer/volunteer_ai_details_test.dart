import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/volunteer/widgets/volunteer_ai_details.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(
    () => (FontLoader(
      FontFamily.pretendard,
    )..addFont(rootBundle.load(Assets.fonts.pretendardRegular))).load(),
  );

  Future<void> show(WidgetTester tester, String notes, {double scale = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(body: VolunteerAiDetails(notes)),
          ),
        ),
      );

  testWidgets('a date at the start of a line is no list number', (
    tester,
  ) async {
    const dates = ['2026. 12. 31.(목)까지 모집', '12. 24.(목) 오리엔테이션'];
    await show(tester, dates.join('\n'));
    for (final date in dates) {
      expect(find.text(date), findsOneWidget);
    }
  });

  testWidgets('a list keeps its numbers on one line and its texts in line', (
    tester,
  ) async {
    for (final scale in [1.0, 2.0]) {
      await show(tester, '1. 신청서 작성\n10. 준비물', scale: scale);
      for (final (number, text) in [('1.', '신청서 작성'), ('10.', '준비물')]) {
        expect(
          tester.getSize(find.text(number)).height,
          tester.getSize(find.text(text)).height,
          reason: '$number at $scale',
        );
      }
      expect(
        tester.getTopLeft(find.text('신청서 작성')).dx,
        tester.getTopLeft(find.text('준비물')).dx,
      );
    }
  });
}
