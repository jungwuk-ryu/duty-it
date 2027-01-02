import 'dart:ui' show SemanticsRole, Tristate;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> showBar(
    WidgetTester tester,
    List<int> calls, {
    Axis axis = Axis.horizontal,
  }) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: Align(
            heightFactor: 1,
            child: SizedBox(
              width: axis == Axis.vertical ? 56 : double.infinity,
              child: StatefulBuilder(
                builder: (_, update) => MainTabBar(
                  axis: axis,
                  selectedIndex: selected,
                  onSelected: (i) {
                    calls.add(i);
                    // A signed-out user is redirected when requesting bookmarks.
                    if (i != 2) update(() => selected = i);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the bar wears the denser glass meant for it', (tester) async {
    await showBar(tester, []);

    final glass = tester.widget<DuitGlass>(
      find
          .descendant(
            of: find.byType(MainTabBar),
            matching: find.byType(DuitGlass),
          )
          .first,
    );
    expect(glass.style, DuitGlassStyle.bar);
  });

  testWidgets('the tab one is on is told by its ink, not by a color', (
    tester,
  ) async {
    await showBar(tester, []);

    LineIcon iconOver(String label) => tester.widget<LineIcon>(
      find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        matching: find.byType(LineIcon),
      ),
    );
    final colors = tester.element(find.byType(MainTabBar)).colors;
    expect(iconOver('행사').color, colors.text);
    expect(iconOver('채용').color, colors.secondaryText);
    expect(iconOver('행사').width, greaterThan(iconOver('채용').width));
    expect(tester.getSize(find.byType(MainTabBar)).height, MainTabBar.extent);
  });

  testWidgets('the tabs of another place rise into a bar that is never empty', (
    tester,
  ) async {
    Future<void> show(List<MainTab> tabs) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: MainTabBar(
            tabs: tabs,
            selectedIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    double heightOf(String label) => tester.getCenter(find.text(label)).dy;

    await show(mainTabs);
    final place = heightOf('행사');
    final others = [
      for (final label in ['함께', '기록'])
        MainTab(label: label, icon: LineIcons.bars),
    ];
    await show(others);
    // The first picture can stay for a while, as the page changes with it.
    for (final label in ['함께', '기록']) {
      final around = find.ancestor(
        of: find.text(label),
        matching: find.byType(Opacity),
      );
      expect(
        tester.widgetList<Opacity>(around).map((e) => e.opacity),
        everyElement(1),
      );
    }
    await tester.pump(const Duration(milliseconds: 60));
    expect(heightOf('함께'), greaterThan(place));
    expect(heightOf('기록'), greaterThan(heightOf('함께')));
    await tester.pumpAndSettle();
    expect(heightOf('기록'), place);
  });

  testWidgets('tap, reselect, and refused tab match the active page', (
    tester,
  ) async {
    final calls = <int>[];
    await showBar(tester, calls);
    for (final label in ['채용', '채용', '북마크']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(calls, [1, 1, 2]);
    final job = tester.getSemantics(find.text('채용')).getSemanticsData();
    expect(job.role, SemanticsRole.tab);
    expect(job.flagsCollection.isSelected, Tristate.isTrue);
    expect(
      tester
          .getSemantics(find.text('북마크'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    expect(
      tester.getCenter(find.byType(FractionallySizedBox)).dx,
      closeTo(tester.getCenter(find.text('채용')).dx, 1),
    );
  });

  testWidgets('vertical lens follows presses and returns after a refused tab', (
    tester,
  ) async {
    final calls = <int>[];
    await showBar(tester, calls, axis: Axis.vertical);
    double tabY(String label) => tester
        .getCenter(
          find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
        )
        .dy;
    double lensY() => tester.getCenter(find.byType(FractionallySizedBox)).dy;

    await tester.tap(find.text('채용'));
    await tester.pumpAndSettle();
    expect(lensY(), closeTo(tabY('채용'), 1));
    final press = await tester.startGesture(tester.getCenter(find.text('캘린더')));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(lensY(), closeTo(tabY('캘린더'), 1));
    expect(calls, [1]);
    await press.cancel();
    await tester.pumpAndSettle();
    expect(lensY(), closeTo(tabY('채용'), 1));

    await tester.tap(find.text('북마크'));
    await tester.pumpAndSettle();
    expect(calls, [1, 2]);
    expect(lensY(), closeTo(tabY('채용'), 1));
    expect(
      tester.getSemantics(find.text('채용')).getSemanticsData().role,
      SemanticsRole.tab,
    );
    expect(
      tester
          .getSemantics(find.text('채용'))
          .getSemanticsData()
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    await tester.tap(find.text('캘린더'));
    await tester.pumpAndSettle();
    expect(calls, [1, 2, 3]);
    expect(lensY(), closeTo(tabY('캘린더'), 1));
  });

  testWidgets('large text rail scrolls in limited height without selecting', (
    tester,
  ) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final calls = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(3)),
          child: Scaffold(
            body: SizedBox(
              width: 72,
              height: 160,
              child: SingleChildScrollView(
                controller: scroll,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 160),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        const SizedBox(height: 60),
                        const Spacer(),
                        MainTabBar(
                          axis: Axis.vertical,
                          selectedIndex: 0,
                          onSelected: calls.add,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.drag(find.text('행사'), const Offset(0, -220));
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(calls, isEmpty);
    await tester.ensureVisible(find.text('캘린더'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('캘린더'));
    await tester.pumpAndSettle();
    expect(calls, [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vertical tabs fill the rail under loose width constraints', (
    tester,
  ) async {
    final calls = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 56,
            child: Column(
              children: [
                MainTabBar(
                  axis: Axis.vertical,
                  selectedIndex: 0,
                  onSelected: calls.add,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(MainTabBar)).width, 56);
    final tabs = find.byType(InkWell);
    for (var i = 0; i < mainTabs.length; i++) {
      expect(tester.getSize(tabs.at(i)).width, 48);
    }
    final calendar = tester.getRect(tabs.last);
    await tester.tapAt(Offset(calendar.left + 2, calendar.center.dy));
    await tester.pumpAndSettle();
    expect(calls, [3]);
  });

  testWidgets('a line sets the second group of a column apart', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 68,
            child: StatefulBuilder(
              builder: (_, update) => Column(
                children: [
                  MainTabBar(
                    axis: Axis.vertical,
                    tabs: [...mainTabs, ...mainTabs.take(2)],
                    secondGroup: 3,
                    selectedIndex: selected,
                    onSelected: (i) => update(() => selected = i),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tabs = find.byType(InkWell);
    // The same height for each, with the line in between.
    for (var i = 0; i < 6; i++) {
      expect(tester.getSize(tabs.at(i)).height, 64);
      if (i == 0) continue;
      expect(
        tester.getTopLeft(tabs.at(i)).dy -
            tester.getBottomLeft(tabs.at(i - 1)).dy,
        closeTo(i == 3 ? 9 : 0, .01),
      );
    }
    for (final i in [2, 3, 5, 0]) {
      await tester.tap(tabs.at(i));
      await tester.pumpAndSettle();
      expect(selected, i);
      final lens = tester.getRect(find.byType(FractionallySizedBox));
      expect(lens.top, closeTo(tester.getTopLeft(tabs.at(i)).dy, .01));
      expect(lens.height, closeTo(64, .01));
    }
  });

  testWidgets('drag previews a tab and commits only on release', (
    tester,
  ) async {
    final calls = <int>[];
    await showBar(tester, calls);
    final start = tester.getCenter(find.text('행사'));
    final end = tester.getCenter(find.text('캘린더'));
    for (final cancel in [true, false]) {
      final gesture = await tester.startGesture(start);
      await gesture.moveTo(tester.getCenter(find.text('채용')));
      await gesture.moveTo(end);
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      expect(
        tester.getCenter(find.byType(FractionallySizedBox)).dx,
        closeTo(end.dx, 1),
      );
      if (cancel) {
        await gesture.cancel();
        await tester.pumpAndSettle();
        expect(calls, isEmpty);
        expect(
          tester.getCenter(find.byType(FractionallySizedBox)).dx,
          closeTo(start.dx, 1),
        );
      } else {
        await gesture.up();
        await tester.pumpAndSettle();
        expect(calls, [3]);
      }
    }
  });
}
