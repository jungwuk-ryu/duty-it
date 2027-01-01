import 'dart:async';

import 'package:duty_it/app/modules/splash/views/app_startup.dart';
import 'package:duty_it/app/modules/splash/views/splash_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a failed plugin and unavailable crash reporter allow a retry', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      AppStartup(
        prepare: () async {
          if (++attempts == 1) throw StateError('unavailable');
        },
        start: () => const MaterialApp(home: Text('started')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('다시 시도'), findsOneWidget);
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text('started'), findsOneWidget);
    expect(attempts, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'a stalled launch times out and cannot start twice on a late reply',
    (tester) async {
      final first = Completer<void>();
      final second = Completer<void>();
      var attempts = 0;
      var starts = 0;
      await tester.pumpWidget(
        AppStartup(
          prepare: () => (++attempts == 1 ? first : second).future,
          start: () {
            starts++;
            return const MaterialApp(home: Text('ready'));
          },
        ),
      );
      expect(find.byType(SplashView), findsOneWidget);
      await tester.pump(const Duration(seconds: 16));
      await tester.pumpAndSettle();
      await tester.tap(find.text('다시 시도'));
      await tester.pump();
      expect(find.byType(SplashView), findsOneWidget);
      first.complete();
      await tester.pump();
      expect(starts, 0);
      second.complete();
      await tester.pumpAndSettle();
      expect(starts, 1);
      expect(find.text('ready'), findsOneWidget);
    },
  );
}
