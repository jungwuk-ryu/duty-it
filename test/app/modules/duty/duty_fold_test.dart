import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_friends_view.dart';
import 'package:duty_it/app/modules/duty/views/duty_records_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_calendar.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_cards.dart';
import 'package:duty_it/app/modules/duty/widgets/next_duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/modules/duty/widgets/records/month_rest.dart';
import 'package:duty_it/app/modules/duty/widgets/records/month_rhythm.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/friend_space.dart';
import '../../../helpers/main_tabs.dart';

const _month = 'D D E O O N N O O D D E E O O D D N N O O E E D O O D D E O N';

/// A phone that is half folded, with its bar at the right.
const _screen = Size(951, 669);
const _rail = 84.0;
const _fold = Rect.fromLTWH(448, 0, 58, 669);

void main() {
  mockAnalytics();
  tearDown(closeDutySpace);

  Future<void> pump(
    WidgetTester tester,
    Map<int, Widget> pages,
    int page, {
    double textScale = 1,
  }) async {
    Get.delete<MainViewController>(force: true);
    final main = Get.put<MainViewController>(MainTabs(pages));
    main.changeTab(page);
    const sides = FakeViewPadding(right: _rail);
    tester.view
      ..padding = sides
      ..viewPadding = sides;
    await pumpDutyPage(
      tester,
      const MainView(),
      duo: const DuoLayoutData(
        isDuo: true,
        verticalBarEdge: 'right',
        divisions: [_fold],
      ),
      size: _screen,
      textScale: textScale,
    );
  }

  Future<DutySpaceFixture> open() async {
    final duty = await DutySpaceFixture.open(ids: _month);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    return duty;
  }

  /// Everything that is asked for stands on one side of the fold.
  void expectOffFold(WidgetTester tester, Finder parts) {
    expect(parts, findsWidgets);
    for (final element in parts.evaluate()) {
      final box = element.renderObject! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (rect.isEmpty) continue;
      expect(
        rect.right <= _fold.left || rect.left >= _fold.right,
        isTrue,
        reason: '$rect of ${element.widget}',
      );
    }
  }

  testWidgets('has the month on one side and the rest on the other', (
    tester,
  ) async {
    await open();
    await pump(tester, {
      MainViewController.dutyCalendar: const DutyCalendarView(),
    }, MainViewController.dutyCalendar);
    expect(
      tester.getRect(find.byType(DutyCalendar)).right,
      lessThanOrEqualTo(_fold.left),
    );
    final card = tester.getRect(find.byType(NextDutyCard));
    expect(card.left, greaterThanOrEqualTo(_fold.right));
    expect(card.right, lessThanOrEqualTo(_screen.width - _rail));

    // A day opens across from the month, which stays in sight.
    await tester.tap(find.bySemanticsLabel(RegExp('^12월 10일')));
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.byType(DutyDaySheet));
    expect(sheet.left, greaterThanOrEqualTo(_fold.right));
    expect(sheet.right, lessThanOrEqualTo(_screen.width - _rail));
    expect(tester.takeException(), isNull);
  });

  testWidgets('has the brushes across from the month', (tester) async {
    final duty = await open();
    await pump(tester, {
      MainViewController.dutyCalendar: const DutyCalendarView(),
    }, MainViewController.dutyCalendar);
    expect(find.byType(NextMonthCard), findsOneWidget);
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(find.byType(NextMonthCard), findsNothing);
    final tray = tester.getRect(find.byType(PaintTray));
    expect(tray.left, greaterThanOrEqualTo(_fold.right));
    // As far from the bar as from the fold.
    expect(
      _screen.width - _rail - tray.right,
      moreOrLessEquals(tray.left - _fold.right),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('has the records on both sides', (tester) async {
    await open();
    await pump(tester, {
      MainViewController.dutyRecords: const DutyRecordsView(),
    }, MainViewController.dutyRecords);
    expect(
      tester.getRect(find.byType(MonthRhythm)).right,
      lessThanOrEqualTo(_fold.left),
    );
    expect(
      tester.getRect(find.byType(MonthRest)).left,
      greaterThanOrEqualTo(_fold.right),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('has the friends on both sides', (tester) async {
    await FriendSpace.open(now: '2026-12-10 20:00');
    await pump(tester, {
      MainViewController.dutyFriends: const DutyFriendsView(),
    }, MainViewController.dutyFriends);
    expectOffFold(tester, find.byType(DutyCard));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps to one side where the letters are large', (tester) async {
    await open();
    await pump(
      tester,
      {MainViewController.dutyRecords: const DutyRecordsView()},
      MainViewController.dutyRecords,
      textScale: 1.6,
    );
    for (final part in [MonthRhythm, MonthRest]) {
      expect(
        tester.getRect(find.byType(part)).right,
        lessThanOrEqualTo(_fold.left),
      );
    }
    expect(tester.takeException(), isNull);
  });
}
