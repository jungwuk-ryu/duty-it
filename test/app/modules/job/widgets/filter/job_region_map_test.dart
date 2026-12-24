import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_region_map.dart';
import 'package:duty_it/app/modules/job/widgets/filter/joined_cells.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Set<WorkRegion> picked;

  setUp(() => picked = {});

  Future<void> open(
    WidgetTester tester, {
    double width = 358,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: StatefulBuilder(
                  builder: (context, setState) => JobRegionMap(
                    picked: picked,
                    onChanged: (regions) => setState(() => picked = regions),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder group(String name) => find.widgetWithText(CategoryTag, name);

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('has every region and every group once', (tester) async {
    await open(tester);

    for (final region in supportedJobFilterWorkRegions) {
      expect(find.text(region.displayName), findsOneWidget);
    }
    for (final name in WidgetRegions.groups.keys) {
      expect(group(name), findsOneWidget);
    }
  });

  testWidgets('picks regions one by one or as a group', (tester) async {
    await open(tester);
    expect(tester.widget<CategoryTag>(group('전국')).isSelected, isTrue);

    await tap(tester, find.text('서울'));
    await tap(tester, find.text('제주'));
    expect(picked, {WorkRegion.seoul, WorkRegion.jeju});
    expect(tester.widget<CategoryTag>(group('전국')).isSelected, isFalse);

    // A group takes in what is left of it, and only then gives it back.
    await tap(tester, group('수도권'));
    expect(picked, {...WidgetRegions.groups['수도권']!, WorkRegion.jeju});
    expect(tester.widget<CategoryTag>(group('수도권')).isSelected, isTrue);
    await tap(tester, group('수도권'));
    expect(picked, {WorkRegion.jeju});

    await tap(tester, group('전국'));
    expect(picked, isEmpty);
  });

  testWidgets('groups go above the map where they do not fit beside it', (
    tester,
  ) async {
    for (final (width, textScale, isBeside) in [
      (358.0, 1.0, true),
      (328.0, 1.0, true),
      // Beside the map they would leave cells too narrow to tap.
      (288.0, 1.0, false),
      (358.0, 2.0, false),
      (280.0, 3.0, false),
    ]) {
      await open(tester, width: width, textScale: textScale);
      expect(tester.takeException(), isNull);
      final map = tester.getRect(find.byType(JoinedCells<WorkRegion>));
      final nationwide = tester.getRect(group('전국'));
      expect(
        nationwide.left > map.right,
        isBeside,
        reason: '$width, ×$textScale',
      );
      expect(nationwide.bottom <= map.top, !isBeside);
      expect(map.right, lessThanOrEqualTo(width));
      expect(
        tester.getCenter(find.text('서울')).dx -
            tester.getCenter(find.text('인천')).dx,
        greaterThanOrEqualTo(48),
      );
    }
  });

  testWidgets('is read row by row, then the groups', (tester) async {
    await open(tester);

    final read = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ];
    expect(read.take(5), ['인천', '서울', '경기', '강원', '충남']);
    expect(read[16], '제주');
    expect(read[17], '전국');
  });

  testWidgets('regions next to each other run into one area', (tester) async {
    picked = {...WidgetRegions.groups['충청권']!, WorkRegion.jeonnam};
    await open(tester);

    final cells = find.byType(JoinedCells<WorkRegion>);
    final origin = tester.getTopLeft(cells);
    Offset between(String first, String second) =>
        Offset.lerp(
          tester.getCenter(find.text(first)),
          tester.getCenter(find.text(second)),
          .5,
        )! -
        origin;
    final colors = tester.element(cells).colors;
    expect(
      find.descendant(of: cells, matching: find.byType(CustomPaint)).first,
      paints
        ..path(color: colors.accent)
        ..path(
          color: colors.accentSurface,
          includes: [between('충남', '세종'), between('세종', '대전')],
          // 제주 is not picked, and too far across the sea to join.
          excludes: [between('충북', '경북'), between('전남', '제주')],
        ),
    );
  });
}
