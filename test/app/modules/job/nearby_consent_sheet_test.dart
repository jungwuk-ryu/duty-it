import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_consent_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the terms can be opened by voice', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: NearbyConsentSheet()),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('필수, 위치기반서비스 이용약관 보기')),
      isSemantics(isLink: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
