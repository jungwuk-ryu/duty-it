import 'dart:async';

import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Completer<bool> change;
  late int calls;

  Future<void> open(WidgetTester tester) async {
    change = Completer<bool>();
    calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => AccountDialog(
                    title: '로그아웃할까요?',
                    content: '로그아웃하면 이 기기로 알림이 오지 않아요.',
                    actionText: '로그아웃',
                    action: () {
                      calls++;
                      return change.future;
                    },
                  ),
                ),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  testWidgets('a change under way keeps the dialog open and busy', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('로그아웃'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Cancelling, tapping outside and confirming again all leave it be.
    await tester.tap(find.text('취소'));
    await tester.tapAt(const Offset(8, 8));
    await tester.tap(find.byType(AppNormalButton));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AccountDialog), findsOneWidget);
    expect(calls, 1);

    // A change that did not go through can be tried again or cancelled.
    change.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.tap(find.text('취소'));
    await tester.pumpAndSettle();
    expect(find.byType(AccountDialog), findsNothing);
  });

  testWidgets('a finished change stays busy until the app restarts', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('로그아웃'));
    await tester.pump();
    change.complete(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // The action is not offered again while the restart is on its way.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<TextButton>(find.byType(TextButton).last).onPressed,
      isNull,
    );
  });
}
