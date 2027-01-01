import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('is read out as one button, with whether it is on', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    for (final isOn in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Center(
              child: SearchRowButton.filter(isOn: isOn, onTap: () {}),
            ),
          ),
        ),
      );
      expect(
        tester.getSemantics(find.byTooltip('필터')),
        isSemantics(
          tooltip: '필터',
          isButton: true,
          isSelected: isOn,
          hasTapAction: true,
        ),
      );
    }
    semantics.dispose();
  });
}
