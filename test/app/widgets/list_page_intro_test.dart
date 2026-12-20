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

  testWidgets('a page with a description shows it under the title', (
    tester,
  ) async {
    await pump(
      tester,
      const ListPageIntro(title: '내 북마크', description: '다시 보고 싶은 것을 모아보세요.'),
    );
    expect(find.text('내 북마크'), findsOneWidget);
    expect(find.text('다시 보고 싶은 것을 모아보세요.'), findsOneWidget);
  });

  testWidgets('a page without one shows its title alone', (tester) async {
    await pump(tester, const ListPageIntro(title: '간호 채용 공고'));
    expect(find.text('간호 채용 공고'), findsOneWidget);
    expect(find.byType(Text), findsOneWidget);
  });
}
