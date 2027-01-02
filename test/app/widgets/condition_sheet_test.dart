import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/duty/widgets/step_button.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const screen = Size(390, 700);
  const indicator = 34.0;

  Future<void> open(
    WidgetTester tester,
    ConditionSheet sheet, {
    bool floats = false,
  }) async {
    tester.view
      ..physicalSize = screen
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 47, bottom: indicator)
      ..viewPadding = const FakeViewPadding(top: 47, bottom: indicator);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const Scaffold()),
    );
    ConditionSheet.show<void>(
      tester.element(find.byType(Scaffold)),
      (_) => sheet,
      floats: floats,
    );
    await tester.pumpAndSettle();
  }

  Finder scroller() => find.descendant(
    of: find.byType(ConditionSheet),
    matching: find.byType(Scrollable),
  );

  List<Widget> rows(int count) => [
    for (var i = 1; i <= count; i++) SizedBox(height: 60, child: Text('$i번')),
  ];

  double endOf(WidgetTester tester, String row) => tester
      .getRect(
        find
            .ancestor(of: find.text(row), matching: find.byType(SizedBox))
            .first,
      )
      .bottom;

  testWidgets('rows without a button run on to the edge of the screen', (
    tester,
  ) async {
    await open(tester, ConditionSheet(title: '알람', children: rows(20)));
    expect(tester.getRect(scroller()).bottom, screen.height);

    // The last one can still be brought up over the home indicator.
    await tester.drag(scroller(), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(endOf(tester, '20번'), screen.height - indicator - 12);
  });

  testWidgets('a short sheet keeps clear of the home indicator', (
    tester,
  ) async {
    await open(tester, ConditionSheet(title: '알람', children: rows(2)));
    expect(endOf(tester, '2번'), screen.height - indicator - 12);
  });

  testWidgets('rows that are built one by one do the same', (tester) async {
    await open(
      tester,
      ConditionSheet(
        title: '알람',
        rowCount: 20,
        rowBuilder: (_, index) => rows(20)[index],
        children: const [],
      ),
    );
    expect(tester.getRect(scroller()).bottom, screen.height);
    await tester.drag(scroller(), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(endOf(tester, '20번'), screen.height - indicator - 12);
  });

  testWidgets('a button stays under the rows', (tester) async {
    await open(
      tester,
      ConditionSheet(title: '알람', onApply: () {}, children: rows(20)),
    );
    final button = tester.getRect(find.byType(AppNormalButton));
    expect(button.bottom, screen.height - indicator - 12);
    expect(tester.getRect(scroller()).bottom, button.top - 8);
  });

  testWidgets('the rows end over the keyboard', (tester) async {
    await open(tester, ConditionSheet(title: '알람', children: rows(20)));
    tester.view
      ..viewInsets = const FakeViewPadding(bottom: 300)
      ..padding = const FakeViewPadding(top: 47);
    await tester.pumpAndSettle();
    expect(tester.getRect(scroller()).bottom, screen.height - 300);
    await tester.drag(scroller(), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(endOf(tester, '20번'), screen.height - 300 - 12);
  });

  group('off the edges', () {
    testWidgets('its rows end over the home indicator', (tester) async {
      await open(
        tester,
        ConditionSheet(title: '알람', children: rows(20)),
        floats: true,
      );
      // It goes on under the indicator, the last row does not.
      final sheet = tester.getRect(find.byType(BottomSheet));
      expect((sheet.left, sheet.right), (8.0, 382.0));
      expect((sheet.top, sheet.bottom), (56.0, screen.height - 8));
      await tester.drag(scroller(), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(endOf(tester, '20번'), screen.height - indicator - 12);
    });

    testWidgets('it stands over the keyboard', (tester) async {
      await open(
        tester,
        ConditionSheet(title: '알람', onApply: () {}, children: rows(20)),
        floats: true,
      );
      tester.view
        ..viewInsets = const FakeViewPadding(bottom: 300)
        ..padding = const FakeViewPadding(top: 47);
      await tester.pumpAndSettle();
      final sheet = tester.getRect(find.byType(BottomSheet));
      expect((sheet.top, sheet.bottom), (55.0, screen.height - 308));
      expect(
        tester.getRect(find.byType(AppNormalButton)).bottom,
        lessThan(sheet.bottom - 11),
      );
    });

    testWidgets('it has a button that closes it, clear of its title', (
      tester,
    ) async {
      const title = '근무별 알람을 정하고 확인하기';
      await open(
        tester,
        ConditionSheet(title: title, children: rows(2)),
        floats: true,
      );
      final close = find.byTooltip('닫기');
      final words = tester.getRect(find.text(title));
      expect(words.right, lessThanOrEqualTo(tester.getRect(close).left + 6));
      await tester.tap(close);
      await tester.pumpAndSettle();
      expect(find.byType(ConditionSheet), findsNothing);
    });

    testWidgets('its buttons are in line', (tester) async {
      await open(
        tester,
        ConditionSheet(
          title: '1월 10일',
          trailing: StepButton(
            icon: Icons.chevron_right_rounded,
            label: '다음 날',
            onTap: () {},
          ),
          children: rows(2),
        ),
        floats: true,
      );
      expect(
        tester.getCenter(find.byIcon(Icons.chevron_right_rounded)).dy,
        tester.getCenter(find.byIcon(Icons.close_rounded)).dy,
      );
    });

    testWidgets('it can be pulled down', (tester) async {
      await open(
        tester,
        ConditionSheet(title: '알람', children: rows(2)),
        floats: true,
      );
      await tester.fling(find.text('알람'), const Offset(0, 300), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(ConditionSheet), findsNothing);
    });
  });
}
