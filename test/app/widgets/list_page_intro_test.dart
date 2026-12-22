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

  group('tabs', () {
    TabController tabs(WidgetTester tester) =>
        tester.widget<TabBar>(find.byType(TabBar)).controller!;

    testWidgets('name each list and switch on a tap', (tester) async {
      var selected = 0;
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => ListPageIntro.tabs(
                tabs: const ['행사', '봉사'],
                selectedTab: selected,
                onTabSelected: (index) => setState(() => selected = index),
              ),
            ),
          ),
        ),
      );
      expect(tabs(tester).index, 0);

      await tester.tap(find.text('봉사'));
      await tester.pumpAndSettle();
      expect(selected, 1);
      expect(tabs(tester).index, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('follow a list switched from elsewhere', (tester) async {
      var selected = 0;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                update = setState;
                return ListPageIntro.tabs(
                  tabs: const ['행사', '봉사'],
                  selectedTab: selected,
                  onTabSelected: (_) {},
                );
              },
            ),
          ),
        ),
      );
      update(() => selected = 1);
      await tester.pumpAndSettle();
      expect(tabs(tester).index, 1);
    });

    testWidgets('keep the title where a plain one sits', (tester) async {
      await pump(tester, const ListPageIntro(title: '간호 채용 공고'));
      final plain = tester.getRect(find.text('간호 채용 공고'));

      await pump(
        tester,
        ListPageIntro.tabs(
          tabs: const ['행사', '봉사'],
          selectedTab: 0,
          onTabSelected: (_) {},
        ),
      );
      final tab = tester.getRect(find.text('행사'));
      expect(tab.top, closeTo(plain.top, 0.5));
      expect(tab.left, closeTo(plain.left, 0.5));
    });
  });
}
