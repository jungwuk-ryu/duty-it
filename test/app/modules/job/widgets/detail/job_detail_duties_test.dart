import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/job_duties.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_duties.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a list keeps its numbers on one line', (tester) async {
    await (FontLoader(
      FontFamily.pretendard,
    )..addFont(rootBundle.load(Assets.fonts.pretendardRegular))).load();
    for (final (number, scale) in [('1', 1.0), ('10', 1.0), ('1', 2.0)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: Scaffold(
              body: JobDetailDuties(
                duties: JobDuties.parse('$number. 환자를 돌봐요.')!,
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.text('$number.')).height,
        tester.getSize(find.text('환자를 돌봐요.')).height,
        reason: '$number at $scale',
      );
    }
  });
}
