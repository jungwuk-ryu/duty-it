import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Shows a filter that is the set of its conditions' names.
  Future<void> show(
    WidgetTester tester,
    Map<String, String> labels, {
    double textScale = 1,
  }) {
    var filter = labels.keys.toSet();
    return tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
              child: StatefulBuilder(
                builder: (_, setState) => FilterConditionChips(
                  conditions: [
                    for (final name in filter)
                      FilterCondition(
                        name: name,
                        label: labels[name]!,
                        without: filter.difference({name}),
                      ),
                  ],
                  onChanged: (next) => setState(() => filter = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  final chips = find.byType(FilterConditionChips<Set<String>>);

  testWidgets('are let go of one by one', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, {'지역': '서울', '고용 형태': '정규직'});
    expect(find.text('정규직'), findsOneWidget);
    final button = find.byTooltip('지역 필터 해제');
    expect(
      tester.getSemantics(button),
      isSemantics(tooltip: '지역 필터 해제', isButton: true, hasTapAction: true),
    );
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('서울'), findsNothing);
    expect(find.text('정규직'), findsOneWidget);

    // With none left they take no room.
    await tester.tap(find.byTooltip('고용 형태 필터 해제'));
    await tester.pumpAndSettle();
    expect(tester.getSize(chips), Size.zero);
    semantics.dispose();
  });

  testWidgets('keep a long name on the screen', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const name = '아주 긴 이름을 가진 별빛 간호 교육 연구 학술 재단';
    await show(tester, {'주최': name, '카테고리': '세미나'}, textScale: 3);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byTooltip('주최 필터 해제')).right, lessThan(320));
    // Held, it says the name in full.
    await tester.longPress(find.text(name));
    await tester.pumpAndSettle();
    expect(find.text(name), findsNWidgets(2));
  });
}
