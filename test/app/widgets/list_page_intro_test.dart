import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/list_page_intro.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pump(WidgetTester tester, ListPageIntro intro) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: intro),
      ),
    );
  }

  testWidgets('a page intro shows its title alone', (tester) async {
    await pump(tester, const ListPageIntro(title: '내 북마크'));
    expect(find.text('내 북마크'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);
  });

  testWidgets('a way onward sits at the end of the title line', (tester) async {
    await pump(
      tester,
      const ListPageIntro(title: '간호 채용 공고', trailing: Text('회사 찾기')),
    );
    final title = tester.getRect(find.text('간호 채용 공고'));
    final action = tester.getRect(find.text('회사 찾기'));
    expect(action.left, greaterThanOrEqualTo(title.right));
    expect(action.center.dy, closeTo(title.center.dy, 1));
  });
}
