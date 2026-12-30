import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/sheet_room.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _phone = Size(390, 844);
const _portrait = Size(820, 1180);
const _landscape = Size(1180, 820);

/// A calendar with a column beside it where the window has room for one.
class _Page extends StatelessWidget {
  const _Page({
    required this.open,
    required this.onDay,
    required this.hasColumn,
  });

  final void Function(BuildContext context) open;
  final VoidCallback onDay;
  final bool hasColumn;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SheetRoom(
      left: 94,
      hasColumn: hasColumn,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [
                TextButton(
                  onPressed: () => open(context),
                  child: const Text('열기'),
                ),
                TextButton(onPressed: onDay, child: const Text('8일')),
              ],
            ),
          ),
          if (hasColumn && AdaptiveLayout.hasColumn(context))
            const SizedBox(
              width: SheetColumn.width,
              child: SheetColumn(child: Text('카드')),
            ),
        ],
      ),
    ),
  );
}

void main() {
  var days = 0;

  Future<void> show(
    WidgetTester tester,
    Size size, {
    bool hasColumn = true,
    bool keepsPageInUse = false,
    WidgetBuilder? sheet,
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    days = 0;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(
      top: padding.top,
      bottom: padding.bottom,
    );
    tester.view.viewPadding = tester.view.padding;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: _Page(
          hasColumn: hasColumn,
          onDay: () => days++,
          open: (context) => ConditionSheet.show<void>(
            context,
            sheet ??
                (_) => const ConditionSheet(
                  title: '하루',
                  children: [TextField(), Text('근무')],
                ),
            keepsPageInUse: keepsPageInUse,
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Rect sheetRect(WidgetTester tester) =>
      tester.getRect(find.byType(ConditionSheet).last);
  double fadeOf(WidgetTester tester) => tester
      .widget<AnimatedOpacity>(
        find.ancestor(
          of: find.text('카드'),
          matching: find.byType(AnimatedOpacity),
        ),
      )
      .opacity;

  testWidgets('a phone has its sheets just off the bottom edge', (
    tester,
  ) async {
    await show(tester, _phone);
    final sheet = sheetRect(tester);
    expect((sheet.left, sheet.right, sheet.bottom), (8.0, 382.0, 836.0));
    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(ConditionSheet), findsNothing);
  });

  testWidgets('a wide window has them as cards over the page', (tester) async {
    await show(tester, _portrait);
    final sheet = sheetRect(tester);
    expect(sheet.width, 514);
    // In the middle of what is right of the places.
    expect(sheet.center.dx, closeTo((94 + 820) / 2, .01));
    expect(sheet.bottom, 1180 - 16);
    // No higher than what it holds.
    expect(sheet.height, lessThan(300));

    await tester.tap(find.byTooltip('닫기'));
    await tester.pumpAndSettle();
    expect(find.byType(ConditionSheet), findsNothing);

    // The page waits, and a tap beside the card closes it.
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('8일'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(days, 0);
    expect(find.byType(ConditionSheet), findsNothing);
  });

  testWidgets('a card is no wider than a narrow window has room for', (
    tester,
  ) async {
    await show(tester, const Size(600, 900));
    final sheet = sheetRect(tester);
    expect((sheet.left, sheet.right), (94 + 16, 600 - 16));
  });

  testWidgets('a card is pulled down like any sheet', (tester) async {
    await show(tester, _portrait);
    final top = sheetRect(tester).top;
    final finger = await tester.startGesture(tester.getCenter(find.text('하루')));
    await finger.moveBy(const Offset(0, 40));
    await finger.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(sheetRect(tester).top, greaterThan(top + 30));
    await finger.moveBy(const Offset(0, -70));
    await finger.up();
    await tester.pumpAndSettle();
    expect(sheetRect(tester).top, closeTo(top, .01));

    await tester.drag(find.text('하루'), const Offset(0, 160));
    await tester.pumpAndSettle();
    expect(find.byType(ConditionSheet), findsNothing);
  });

  testWidgets('a card keeps above the keyboard and off the system\'s buttons', (
    tester,
  ) async {
    await show(
      tester,
      _portrait,
      padding: const EdgeInsets.only(top: 24, bottom: 48),
      sheet: (_) => const ConditionSheet(
        title: '하루',
        children: [TextField(), SizedBox(height: 1400)],
      ),
    );
    var sheet = sheetRect(tester);
    expect(sheet.bottom, lessThan(1180 - 48));
    expect(sheet.top, 94);

    tester.view.padding = FakeViewPadding(top: 24);
    tester.view.viewInsets = FakeViewPadding(bottom: 400);
    await tester.pumpAndSettle();
    sheet = sheetRect(tester);
    expect(sheet.bottom, 1180 - 410);
    expect(sheet.top, 34);
  });

  testWidgets('a calendar\'s column is where its sheets go', (tester) async {
    await show(tester, _landscape, padding: const EdgeInsets.only(top: 24));
    expect(sheetRect(tester), const Rect.fromLTRB(1180 - 402, 27, 1170, 810));
    expect(fadeOf(tester), 0);

    // The page waits as it does under a card.
    await tester.tap(find.text('8일'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(days, 0);
    expect(find.byType(ConditionSheet), findsNothing);
    expect(fadeOf(tester), 1);
  });

  testWidgets('the calendar stays in use beside its day', (tester) async {
    await show(tester, _landscape, keepsPageInUse: true);
    final handle = tester.ensureSemantics();
    await tester.pump();
    await tester.tap(find.text('8일'));
    await tester.pumpAndSettle();
    expect(days, 1);
    expect(find.byType(ConditionSheet), findsOneWidget);
    // For a screen reader too.
    expect(find.semantics.byLabel('8일'), findsOne);
    expect(find.semantics.byLabel('카드'), findsNothing);
    handle.dispose();

    // Another over it puts both out of reach.
    unawaitedShow(tester);
    await tester.pumpAndSettle();
    expect(find.byType(ConditionSheet), findsNWidgets(2));
    await tester.tap(find.text('8일'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(days, 1);
    expect(find.byType(ConditionSheet), findsOneWidget);
    expect(fadeOf(tester), 0);

    // Beside the pane there is nothing to touch, so it closes it.
    await tester.tapAt(const Offset(1176, 400));
    await tester.pumpAndSettle();
    expect(find.byType(ConditionSheet), findsNothing);
    expect(fadeOf(tester), 1);
  });

  testWidgets('in a narrower window its day waits like any other', (
    tester,
  ) async {
    await show(tester, _portrait, keepsPageInUse: true);
    expect(sheetRect(tester).width, 514);
    await tester.tap(find.text('8일'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(days, 0);
    expect(find.byType(ConditionSheet), findsNothing);
  });

  testWidgets('what is typed stays when the window turns', (tester) async {
    await show(tester, _landscape, keepsPageInUse: true);
    await tester.enterText(find.byType(TextField), '부산');
    for (final (size, width) in [
      (_portrait, 514.0),
      (_phone, 374.0),
      (_landscape, 392.0),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(sheetRect(tester).width, width);
      expect(find.text('부산'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a page without a column has cards however wide it is', (
    tester,
  ) async {
    await show(tester, _landscape, hasColumn: false, keepsPageInUse: true);
    expect(sheetRect(tester).width, 514);
  });

  testWidgets('a button stays at the foot of the column', (tester) async {
    await show(
      tester,
      _landscape,
      sheet: (_) => ConditionSheet(
        title: '하루',
        onApply: () {},
        children: const [Text('근무')],
      ),
    );
    expect(tester.getBottomLeft(find.text('적용하기')).dy, greaterThan(810 - 60));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // A card holds no more than it needs.
    tester.view.physicalSize = _portrait;
    await tester.pumpAndSettle();
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(sheetRect(tester).height, lessThan(220));
  });
}

/// Opens a sheet of the ordinary kind from the one that is open.
void unawaitedShow(WidgetTester tester) => ConditionSheet.show<void>(
  tester.element(find.byType(ConditionSheet)),
  (_) => const ConditionSheet(title: '근무 바꾸기', children: [Text('데이')]),
);
