import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/filter_line.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> show(
    WidgetTester tester, {
    required int count,
    double textScale = 1,
  }) async {
    tester.view
      ..physicalSize = const Size(390, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: FilterLine(
                  filters: [
                    for (var i = 0; i < count; i++) Chip(label: Text('조건 $i')),
                  ],
                  sort: TextButton(onPressed: () {}, child: const Text('정렬')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Rect of(WidgetTester tester, String text) => tester.getRect(find.text(text));

  testWidgets('is one line, however many there are', (tester) async {
    for (final count in [0, 1, 8]) {
      await show(tester, count: count);
      final sort = of(tester, '정렬');
      expect(sort.right, greaterThan(350));
      if (count == 0) continue;
      expect(of(tester, '조건 0').center.dy, closeTo(sort.center.dy, 1));
      expect(tester.takeException(), isNull);
    }
    // Those out of sight are brought there.
    final sort = of(tester, '정렬');
    expect(of(tester, '조건 7').left, greaterThan(sort.left));
    await tester.drag(find.text('조건 0'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(of(tester, '조건 7').right, lessThan(sort.left));
  });

  testWidgets('wraps with large text', (tester) async {
    await show(tester, count: 6, textScale: 2);
    for (var i = 0; i < 6; i++) {
      expect(of(tester, '조건 $i').right, lessThan(390));
    }
    expect(tester.takeException(), isNull);
  });
}
