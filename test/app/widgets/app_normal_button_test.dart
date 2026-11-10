import 'dart:async';

import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'disabled shared button cannot submit; enabling restores keyboard activation',
    (tester) async {
      var enabled = false;
      var calls = 0;
      late StateSetter rebuild;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return AppNormalButton(
                  text: '알림 받기',
                  enabled: enabled,
                  onTap: () => calls++,
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('알림 받기'));
      await tester.pumpAndSettle();
      expect(calls, 0);
      rebuild(() => enabled = true);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'shared primary action prevents duplicate asynchronous submissions',
    (tester) async {
      final response = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: AppNormalButton(
              text: '알림 받기',
              onTap: () async {
                calls++;
                await response.future;
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('알림 받기'));
      await tester.tap(find.text('알림 받기'));
      expect(calls, 1);
      response.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
