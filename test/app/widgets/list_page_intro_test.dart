import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a switcher names each list and switches on a tap', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListPageIntro.switcher(
              titles: const ['행사', '봉사'],
              selectedTitle: selected,
              onTitleSelected: (index) => setState(() => selected = index),
              description: selected == 0 ? '행사 설명' : '봉사 설명',
            ),
          ),
        ),
      ),
    );
    final semantics = tester.ensureSemantics();

    // The list shown is selected; the other one switches.
    expect(
      tester.getSemantics(find.text('행사')),
      matchesSemantics(
        label: '행사',
        isButton: true,
        isSelected: true,
        hasSelectedState: true,
      ),
    );
    expect(
      tester.getSemantics(find.text('봉사')),
      matchesSemantics(
        label: '봉사',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    // A tap anywhere near the word, not on its letters alone, switches.
    final volunteer = tester.getRect(find.text('봉사'));
    expect(
      tester
          .getSize(
            find.ancestor(
              of: find.text('봉사'),
              matching: find.byType(GestureDetector),
            ),
          )
          .height,
      greaterThanOrEqualTo(44),
    );
    await tester.tapAt(volunteer.centerRight + const Offset(8, 0));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(find.text('봉사 설명'), findsOneWidget);
    expect(find.text('행사 설명'), findsNothing);
    semantics.dispose();
  });

  testWidgets('a plain intro shows its one title', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: ListPageIntro(title: '채용', description: '채용 설명'),
        ),
      ),
    );
    expect(find.text('채용'), findsOneWidget);
    expect(find.byType(GestureDetector), findsNothing);
  });
}
