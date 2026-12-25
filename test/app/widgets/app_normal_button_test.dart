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

  testWidgets('loading shows progress in the label\'s place and ignores taps', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var loading = false;
    var calls = 0;
    late StateSetter rebuild;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: StatefulBuilder(
              builder: (_, setState) {
                rebuild = setState;
                return AppNormalButton(
                  text: '로그아웃',
                  loading: loading,
                  onTap: () => calls++,
                );
              },
            ),
          ),
        ),
      ),
    );
    final idle = tester.getSize(find.byType(AppNormalButton));

    rebuild(() => loading = true);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.getSize(find.byType(AppNormalButton)), idle);
    // Screen readers still hear what the button is doing.
    expect(find.bySemanticsLabel('로그아웃'), findsOneWidget);
    await tester.tap(find.byType(AppNormalButton));
    await tester.pump(const Duration(milliseconds: 300));
    expect(calls, 0);

    rebuild(() => loading = false);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.byType(AppNormalButton));
    await tester.pumpAndSettle();
    expect(calls, 1);
    semantics.dispose();
  });
}
