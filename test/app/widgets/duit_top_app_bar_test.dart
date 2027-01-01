import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/duit_scroll_edge_blur.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/shown_text.dart';

void main() {
  group('a tab app bar', () {
    const statusBar = 47.0;
    const barBottom = statusBar + DuitTopAppBar.height;
    late ScrollController scroll;

    Future<void> pump(WidgetTester tester, {ScrollPhysics? physics}) async {
      tester.view.physicalSize = const Size(402, 874);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = const FakeViewPadding(top: statusBar);
      addTearDown(tester.view.reset);
      scroll = ScrollController();
      addTearDown(scroll.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: CustomScrollView(
              controller: scroll,
              physics: physics,
              slivers: [
                const DuitTopAppBarSliver(child: Text('듀잇')),
                SliverList.builder(
                  itemCount: 40,
                  itemBuilder: (_, i) =>
                      SizedBox(height: 100, child: Text('카드 $i')),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Offset bar(WidgetTester tester) => tester.getTopLeft(find.text('듀잇'));

    double blurStrength(WidgetTester tester) => tester
        .widget<Opacity>(
          find
              .ancestor(
                of: find.byType(DuitScrollEdgeBlur),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    testWidgets('sits below the status bar, clear at the top of the list', (
      tester,
    ) async {
      await pump(tester);
      expect(bar(tester), const Offset(16, statusBar));
      expect(tester.getTopLeft(find.text('카드 0')).dy, barBottom);
      expect(find.byType(DuitScrollEdgeBlur), findsNothing);
    });

    testWidgets('stays as the list scrolls under it, blurring what passes', (
      tester,
    ) async {
      await pump(tester);
      scroll.jumpTo(16);
      await tester.pump();
      expect(bar(tester), const Offset(16, statusBar));
      expect(blurStrength(tester), .5);

      scroll.jumpTo(600);
      await tester.pump();
      expect(bar(tester), const Offset(16, statusBar));
      expect(blurStrength(tester), 1);
      // From the screen's edge, through the bar, fading out just below it.
      final blur = tester.getRect(find.byType(DuitScrollEdgeBlur));
      expect(blur.top, 0);
      expect(blur.bottom, barBottom + 32);
    });

    testWidgets('stays put while the list is pulled down', (tester) async {
      await pump(tester, physics: const BouncingScrollPhysics());
      final pull = await tester.startGesture(
        tester.getCenter(find.text('카드 2')),
      );
      await pull.moveBy(const Offset(0, 20));
      await pull.moveBy(const Offset(0, 100));
      await tester.pump();
      expect(tester.getTopLeft(find.text('카드 0')).dy, greaterThan(barBottom));
      expect(bar(tester), const Offset(16, statusBar));
      await pull.up();
      await tester.pumpAndSettle();
    });
  });

  testWidgets("the bar's buttons are read once", (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: DuitTopAppBar(
            showNotifications: true,
            hasNewNotification: false,
            onNotificationsTap: () {},
            onMenuTap: () {},
          ),
        ),
      ),
    );
    for (final name in ['알림', '메뉴']) {
      // An iPhone reads the tooltip after the label.
      final data = tester
          .getSemantics(find.bySemanticsLabel(name))
          .getSemanticsData();
      expect(data.label, name);
      expect(data.tooltip, isEmpty);
    }
    semantics.dispose();
  });

  testWidgets("the bar's name stays whole in larger text", (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              DuitTopAppBarSliver(
                child: DuitTopAppBar(
                  showNotifications: true,
                  hasNewNotification: false,
                  onNotificationsTap: () {},
                  onMenuTap: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );

    expect(drawnWhole(tester, find.text('듀잇')), isTrue);
  });
}
