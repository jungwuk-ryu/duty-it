import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_entry.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/decor_tray.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_add_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_navigation.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/paint_tray.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/main/views/main_view.dart';
import 'package:duty_it/app/modules/main/widgets/main_tab_bar.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/fake_friend_server.dart';
import '../../../helpers/friend_line.dart';
import '../../../helpers/main_tabs.dart';
import '../../../helpers/shown_text.dart';

void main() {
  mockAnalytics();
  tearDown(closeDutySpace);

  Future<(DutySpaceFixture, MainViewController)> open({
    DutyRole? role,
    bool opensFirst = true,
    String ids = 'D D E',
    Map<int, Widget> pages = const {},
  }) async {
    final duty = await DutySpaceFixture.open(ids: ids);
    duty.store.saveSettings(
      DutySpaceSettings(role: role, opensFirst: opensFirst),
    );
    Get.delete<MainViewController>(force: true);
    return (duty, Get.put<MainViewController>(MainTabs(pages)));
  }

  group('starts', () {
    test('on the roster for a nurse, even while it is empty', () async {
      for (final ids in ['D D E', '']) {
        final (_, main) = await open(role: DutyRole.nurse, ids: ids);
        expect(main.pageIndex.value, MainViewController.dutyCalendar);
        // Going back from there leaves the app.
        expect(main.canGoBackInDuty, isFalse);
        closeDutySpace();
      }
    });

    test('on the events for everyone else', () async {
      for (final (role, opensFirst, ids) in [
        (null, true, 'D D E'),
        (DutyRole.student, true, 'D D E'),
        (DutyRole.nurse, false, 'D D E'),
      ]) {
        final (_, main) = await open(
          role: role,
          opensFirst: opensFirst,
          ids: ids,
        );
        expect(main.pageIndex.value, 0, reason: '$role $opensFirst $ids');
        closeDutySpace();
      }
    });
  });

  test('the calendar tab leads a nurse to the roster and back', () async {
    final (_, main) = await open(role: DutyRole.nurse, opensFirst: false);
    main.changeTab(1);
    main.changeTab(MainViewController.calendar);
    expect(main.pageIndex.value, MainViewController.dutyCalendar);
    expect(main.canGoBackInDuty, isTrue);
    main.changeTab(MainViewController.dutyRecords);
    main.leaveDutySpace();
    expect(main.pageIndex.value, 1);
  });

  test('bookmarks are no way back once signed out', () async {
    final (_, main) = await open(role: DutyRole.nurse, opensFirst: false);
    main.pageIndex.value = MainViewController.bookmarks;
    main.changeTab(MainViewController.calendar);
    main.leaveDutySpace();
    expect(main.pageIndex.value, 0);
  });

  test('a role taken up or laid down moves the calendar', () async {
    final (duty, main) = await open();
    main.changeTab(MainViewController.calendar);
    expect(main.pageIndex.value, MainViewController.calendar);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await Future<void>.delayed(Duration.zero);
    expect(main.pageIndex.value, MainViewController.dutyCalendar);
    main.changeTab(MainViewController.dutyRecords);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
    await Future<void>.delayed(Duration.zero);
    expect(main.pageIndex.value, MainViewController.calendar);
    // Elsewhere nothing moves.
    main.changeTab(0);
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await Future<void>.delayed(Duration.zero);
    expect(main.pageIndex.value, 0);
  });

  test('its own tab again goes to the top', () async {
    final (duty, main) = await open(role: DutyRole.nurse);
    var scrolls = 0;
    duty.space.scrollToTop = () => scrolls++;
    main.changeTab(MainViewController.dutyCalendar);
    main.changeTab(MainViewController.calendar);
    expect(scrolls, 2);
  });

  testWidgets('its tabs stand where the others did', (tester) async {
    final (_, main) = await open(role: DutyRole.nurse, opensFirst: false);
    await pumpDutyPage(tester, const MainView());
    expect(find.text('채용'), findsOneWidget);
    expect(find.byType(DutyAddButton), findsNothing);

    await tester.tap(find.text('캘린더'));
    await tester.pumpAndSettle();
    expect(find.text('채용'), findsNothing);
    expect(find.text('기록'), findsOneWidget);
    expect(find.byType(DutyAddButton), findsOneWidget);
    expect(find.byKey(const ValueKey('/duty')), findsOneWidget);

    await tester.tap(find.text('기록'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('/duty/records')), findsOneWidget);
    expect(main.pageIndex.value, MainViewController.dutyRecords);

    await tester.tap(find.bySemanticsLabel('행사와 채용으로 돌아가기'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('/home')), findsOneWidget);
    expect(find.text('채용'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the pieces of the bar share one copy of the page', (
    tester,
  ) async {
    await open(role: DutyRole.nurse);
    await pumpDutyPage(tester, const MainView(), moves: true);
    expect(
      find.descendant(
        of: find.byType(DuitGlassGroup),
        matching: find.byType(DuitGlass),
      ),
      findsNWidgets(3),
    );
    expect(
      find.ancestor(
        of: find.byType(MainTabBar),
        matching: find.byType(DuitGlassGroup),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the buttons beside the tabs leave as the next one comes', (
    tester,
  ) async {
    await open(role: DutyRole.nurse);
    await pumpDutyPage(tester, const MainView(), moves: true);
    final back = find.bySemanticsLabel('행사와 채용으로 돌아가기');
    final button = find.byType(DutyAddButton);
    final full = tester.getRect(button).width;
    await tester.tap(back);
    await tester.pump();
    // The page is new, and the buttons are still all there.
    expect(tester.getRect(button).width, full);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getRect(button).width, inExclusiveRange(0, full));
    await tester.pump(const Duration(seconds: 1));
    expect(button, findsNothing);
  });

  group('friends', () {
    late FriendLine line;

    Future<(DutySpaceFixture, MainViewController)> openWithFriends() async {
      final duty = await DutySpaceFixture.open(
        ids: 'D D E',
        friends: (now) {
          final server = FakeFriendServer(now: now);
          return line = FriendLine(server, me: server.add('나'));
        },
      );
      Get.delete<MainViewController>(force: true);
      final main = Get.put<MainViewController>(MainTabs())
        ..changeTab(MainViewController.calendar);
      return (duty, main);
    }

    testWidgets('have a tab where the server knows of them', (tester) async {
      final (_, main) = await openWithFriends();
      await pumpDutyPage(tester, const MainView());
      await tester.tap(find.text('함께'));
      await tester.pumpAndSettle();
      expect(main.pageIndex.value, MainViewController.dutyFriends);
      expect(find.byKey(const ValueKey('/duty/friends')), findsOneWidget);

      // Records keep their place behind it.
      await tester.tap(find.text('기록'));
      await tester.pumpAndSettle();
      expect(main.pageIndex.value, MainViewController.dutyRecords);
      closeDutySpace();
    });

    testWidgets('leave no tab behind when it no longer does', (tester) async {
      final (duty, main) = await openWithFriends();
      await pumpDutyPage(tester, const MainView());
      await tester.tap(find.text('함께'));
      await tester.pumpAndSettle();
      line.trouble = 404;
      await duty.friends.refresh();
      await tester.pumpAndSettle();
      expect(find.text('함께'), findsNothing);
      expect(main.pageIndex.value, MainViewController.dutyCalendar);
      expect(find.text('기록'), findsOneWidget);
      closeDutySpace();
    });

    testWidgets('have none without a word from the server', (tester) async {
      final (_, main) = await open(role: DutyRole.nurse);
      await pumpDutyPage(tester, const MainView());
      expect(find.text('캘린더'), findsOneWidget);
      expect(find.text('함께'), findsNothing);
      expect(main.dutyPages, [
        MainViewController.dutyCalendar,
        MainViewController.dutyRecords,
      ]);
    });
  });

  testWidgets('back ends painting first, then leaves the roster', (
    tester,
  ) async {
    final (duty, main) = await open(role: DutyRole.nurse, opensFirst: false);
    main.changeTab(MainViewController.calendar);
    await pumpDutyPage(tester, const MainView());
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(find.byType(PaintTray), findsOneWidget);
    expect(find.byType(MainTabBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(duty.space.isPainting.value, isFalse);
    expect(find.byType(MainTabBar), findsOneWidget);
    expect(main.isInDutySpace, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(main.pageIndex.value, 0);
  });

  testWidgets('back ends decorating first, then leaves the roster', (
    tester,
  ) async {
    final (duty, main) = await open(role: DutyRole.nurse, opensFirst: false);
    main.changeTab(MainViewController.calendar);
    await pumpDutyPage(tester, const MainView());
    duty.decor.start();
    await tester.pumpAndSettle();
    expect(find.byType(DecorTray), findsOneWidget);
    expect(find.byType(MainTabBar), findsNothing);
    // The brush takes its place, and the other way round.
    duty.space.startPainting();
    await tester.pumpAndSettle();
    expect(find.byType(DecorTray), findsNothing);
    expect(find.byType(PaintTray), findsOneWidget);
    duty.decor.start();
    await tester.pumpAndSettle();
    expect(find.byType(DecorTray), findsOneWidget);
    expect(find.byType(PaintTray), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(duty.decor.isOn.value, isFalse);
    expect(find.byType(MainTabBar), findsOneWidget);
    expect(main.isInDutySpace, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(main.pageIndex.value, 0);
  });

  /// Only opens what is tapped: no system here has room for widgets.
  HomeWidgetService widgetLinks() => HomeWidgetService(
    platform: HomeWidgetPlatform(platform: TargetPlatform.macOS),
    logEvent: (_, _) {},
  )..markNavigationReady();

  testWidgets('a home-screen widget opens its day over the roster', (
    tester,
  ) async {
    final (duty, main) = await open(role: DutyRole.nurse, opensFirst: false);
    await pumpDutyPage(tester, const MainView());
    final widgets = widgetLinks();
    expect(
      widgets.handleLink(
        Uri.parse(
          'dutyit://calendar?date=2026-12-17&bookmarks=0&from=schedule_small',
        ),
      ),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(main.pageIndex.value, MainViewController.dutyCalendar);
    expect(duty.space.requestedDay.value, DateTime.utc(2026, 12, 17));

    // Everyone else has the day's list under the calendar.
    duty.space.requestedDay.value = null;
    duty.store.saveSettings(const DutySpaceSettings());
    await tester.pumpAndSettle();
    widgets.handleLink(
      Uri.parse('dutyit://calendar?date=2026-12-18&bookmarks=0&from=x'),
    );
    await tester.pumpAndSettle();
    expect(main.pageIndex.value, MainViewController.calendar);
    expect(duty.space.requestedDay.value, isNull);
  });

  testWidgets('the roster\'s own widget opens what it shows', (tester) async {
    final (duty, main) = await open(role: DutyRole.nurse, opensFirst: false);
    await pumpDutyPage(tester, const MainView());
    final widgets = widgetLinks();
    Future<void> tap(String link) async {
      widgets.handleLink(Uri.parse(link));
      await tester.pumpAndSettle();
    }

    // The next duty is today's card, with all there is to say of it.
    duty.calendar.showMonth(DateTime(2025));
    await tap('dutyit://duty?from=duty_small');
    expect(main.pageIndex.value, MainViewController.dutyCalendar);
    expect(duty.calendar.isTodaySelected, isTrue);
    expect(duty.store.cardFolded.value, isFalse);
    expect(duty.space.requestedDay.value, isNull);

    await tap('dutyit://duty?date=2027-01-02&from=duty_medium');
    expect(duty.space.requestedDay.value, DateTime.utc(2027, 1, 2));
    duty.space.requestedDay.value = null;

    // An empty month leads to the first day without a duty: the third of
    // December has one, and January none.
    await tap('dutyit://duty?date=2026-12-01&add=1');
    expect(find.byType(DutyAddSheet), findsOneWidget);
    expect(duty.calendar.currentDate.month, 12);
    Get.back<void>();
    await tester.pumpAndSettle();
    await tap('dutyit://duty?date=2027-01-01&add=1');
    expect(find.byType(DutyAddSheet), findsOneWidget);
    expect(duty.calendar.currentDate.month, 1);
  });

  testWidgets('the roster\'s widget makes nobody a nurse', (tester) async {
    final (duty, main) = await open();
    await pumpDutyPage(tester, const MainView());
    final widgets = widgetLinks();

    widgets.handleLink(Uri.parse('dutyit://duty?date=2026-12-17'));
    await tester.pumpAndSettle();
    expect(main.pageIndex.value, MainViewController.calendar);
    expect(duty.calendar.selectedDay.day, 17);
    // Their calendar opens it.
    expect(duty.space.requestedDay.value, DateTime.utc(2026, 12, 17));
    expect(duty.store.settings.value.role, isNull);

    // Putting a roster in starts with who is asking.
    widgets.handleLink(Uri.parse('dutyit://duty?add=1'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyRoleSheet), findsOneWidget);
    expect(duty.store.settings.value.role, isNull);
    expect(main.pageIndex.value, MainViewController.calendar);
  });

  testWidgets('another tab ends painting and decorating', (tester) async {
    final (duty, main) = await open(role: DutyRole.nurse);
    duty.space.startPainting();
    main.changeTab(0);
    expect(duty.space.isPainting.value, isFalse);
    main.changeTab(MainViewController.calendar);
    duty.decor.start();
    main.changeTab(MainViewController.dutyRecords);
    expect(duty.decor.isOn.value, isFalse);
  });

  group('a wide window', () {
    const size = Size(1000, 700);

    MainTabBar bar(WidgetTester tester) =>
        tester.widget<MainTabBar>(find.byType(MainTabBar));

    testWidgets('has a nurse\'s places after everybody\'s', (tester) async {
      final (duty, main) = await open(role: DutyRole.nurse);
      await pumpDutyPage(tester, const MainView(), size: size);
      expect(bar(tester).tabs.map((tab) => tab.label), [
        '행사',
        '채용',
        '북마크',
        '캘린더',
        '기록',
      ]);
      expect(bar(tester).secondGroup, 3);
      expect(bar(tester).selectedIndex, 3);
      expect(find.byType(DutyAddButton), findsOneWidget);

      // From the roster to the jobs and to the records, each in one step.
      await tester.tap(find.text('채용'));
      await tester.pumpAndSettle();
      expect(main.pageIndex.value, MainViewController.jobs);
      expect(bar(tester).selectedIndex, 1);
      expect(find.byType(DutyAddButton), findsOneWidget);
      await tester.tap(find.text('기록'));
      await tester.pumpAndSettle();
      expect(main.pageIndex.value, MainViewController.dutyRecords);
      expect(bar(tester).selectedIndex, 4);

      main.changeTab(MainViewController.dutyCalendar);
      duty.space.startPainting();
      await tester.pumpAndSettle();
      expect(find.byType(PaintTray), findsOneWidget);
      expect(find.byType(MainTabBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('leads on from a day that is open', (tester) async {
      final (duty, main) = await open(
        role: DutyRole.nurse,
        pages: {MainViewController.dutyCalendar: const DutyCalendarView()},
      );
      await pumpDutyPage(tester, const MainView(), size: const Size(1180, 820));
      Future<void> openDay() async {
        await tester.tap(find.bySemanticsLabel(RegExp('^12월 10일')));
        await tester.pumpAndSettle();
        expect(find.byType(DutyDaySheet), findsOneWidget);
      }

      // The menu is there all the time, and closes what is open.
      await openDay();
      await tester.tap(find.text('기록'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsNothing);
      expect(main.pageIndex.value, MainViewController.dutyRecords);

      // So does what can be added, wherever it is asked for.
      main.changeTab(MainViewController.dutyCalendar);
      await tester.pumpAndSettle();
      await openDay();
      await tester.tap(find.byType(DutyAddButton));
      await tester.pumpAndSettle();
      expect(find.byType(DutyDaySheet), findsNothing);
      expect(find.byType(DutyAddSheet), findsOneWidget);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.byType(DutyAddSheet), findsNothing);
      expect(duty.space.isPainting.value, isFalse);
    });

    testWidgets('paints in sight of the calendar', (tester) async {
      final (duty, main) = await open(role: DutyRole.nurse);
      await pumpDutyPage(tester, const MainView(), size: size);
      main.changeTab(MainViewController.dutyRecords);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DutyAddButton));
      await tester.pumpAndSettle();
      await tester.tap(findText('손가락으로 칠하기'));
      await tester.pumpAndSettle();
      expect(main.pageIndex.value, MainViewController.dutyCalendar);
      expect(duty.space.isPainting.value, isTrue);
      expect(find.byType(PaintTray), findsOneWidget);
    });

    testWidgets('has room for the friends once there are any', (tester) async {
      late FriendLine line;
      final duty = await DutySpaceFixture.open(
        ids: 'D D E',
        friends: (now) {
          final server = FakeFriendServer(now: now);
          return line = FriendLine(server, me: server.add('나'));
        },
      );
      Get.delete<MainViewController>(force: true);
      final main = Get.put<MainViewController>(MainTabs());
      await pumpDutyPage(tester, const MainView(), size: size);
      await tester.tap(find.text('기록'));
      await tester.pumpAndSettle();
      expect(bar(tester).tabs, hasLength(6));
      expect(bar(tester).selectedIndex, 5);
      expect(main.pageIndex.value, MainViewController.dutyRecords);

      line.trouble = 404;
      await duty.friends.refresh();
      await tester.pumpAndSettle();
      expect(bar(tester).tabs, hasLength(5));
      expect(bar(tester).selectedIndex, 4);
      closeDutySpace();
    });

    // The screens of a folding phone, and its bar beside the page.
    for (final screen in const [Size(466, 678), Size(951, 669)]) {
      testWidgets('of $screen lets the places take turns', (tester) async {
        final (_, main) = await open(role: DutyRole.nurse);
        const foot = FakeViewPadding(bottom: 34);
        tester.view
          ..padding = foot
          ..viewPadding = foot;
        await pumpDutyPage(
          tester,
          const MainView(),
          duo: DuoLayoutData(
            isDuo: true,
            verticalBarEdge: 'right',
            // The clock and the camera.
            obstructions: [Rect.fromLTWH(screen.width - 72, 0, 72, 177)],
          ),
          size: screen,
        );
        void expectAllInReach() {
          for (final part in [
            MainTabBar,
            DutyRoundButton,
            AssistantEntryButton,
          ]) {
            for (final element in find.byType(part).evaluate()) {
              final box = element.renderObject! as RenderBox;
              final rect = box.localToGlobal(Offset.zero) & box.size;
              expect(rect.top, greaterThanOrEqualTo(0), reason: '$part');
              expect(
                rect.bottom,
                lessThanOrEqualTo(screen.height - 34),
                reason: '$part',
              );
            }
          }
        }

        expect(bar(tester).tabs.map((tab) => tab.label), ['캘린더', '기록']);
        expect(find.byType(DutyAddButton), findsOneWidget);
        expectAllInReach();
        await tester.tap(find.text('기록'));
        await tester.pumpAndSettle();
        expect(main.pageIndex.value, MainViewController.dutyRecords);

        await tester.tap(find.bySemanticsLabel('행사와 채용으로 돌아가기'));
        await tester.pumpAndSettle();
        expect(bar(tester).tabs.map((tab) => tab.label), [
          '행사',
          '채용',
          '북마크',
          '캘린더',
        ]);
        expect(find.byType(DutyAddButton), findsNothing);
        expectAllInReach();
        await tester.tap(find.text('캘린더'));
        await tester.pumpAndSettle();
        expect(main.pageIndex.value, MainViewController.dutyCalendar);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('has the four places for everybody else', (tester) async {
      final (duty, _) = await open(role: DutyRole.student);
      await pumpDutyPage(tester, const MainView(), size: size);
      expect(bar(tester).tabs, hasLength(4));
      expect(bar(tester).secondGroup, isNull);
      expect(find.byType(DutyAddButton), findsNothing);

      // Whoever begins to work in the meantime has them at once.
      duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
      await tester.pumpAndSettle();
      expect(bar(tester).tabs, hasLength(5));
      expect(find.byType(DutyAddButton), findsOneWidget);
    });
  });
}
