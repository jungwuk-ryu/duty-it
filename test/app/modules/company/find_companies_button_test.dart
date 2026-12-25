import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/company/widgets/find_companies_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the company search can be opened by voice', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: Center(child: FindCompaniesButton())),
      ),
    );
    expect(
      tester.getSemantics(find.bySemanticsLabel('회사 찾기')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
