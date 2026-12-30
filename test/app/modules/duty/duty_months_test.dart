import 'dart:ui' show lerpDouble;

import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:duty_it/app/modules/duty/views/duty_calendar_view.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_layers_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_months.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/calendar_notes.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

const _december =
    'D D E E O O D '
    'D D E N N N O '
    'O E E E O O D '
    'D D N N O O E '
    'E D O';

/// Two fingers over [between] that go from [from] to [to] apart.
Future<List<TestGesture>> _pinch(
  WidgetTester tester,
  Offset between, {
  required double from,
  required double to,
  bool lifts = true,
}) async {
  Offset reach(double apart) => Offset(0, apart / 2);
  final fingers = [
    await tester.startGesture(between - reach(from)),
    await tester.startGesture(between + reach(from)),
  ];
  for (var step = 1; step <= 10; step++) {
    final apart = reach(lerpDouble(from, to, step / 10)!);
    await fingers.first.moveTo(between - apart);
    await fingers.last.moveTo(between + apart);
    await tester.pump(const Duration(milliseconds: 16));
  }
  if (lifts) {
    for (final finger in fingers) {
      await finger.up();
    }
    await tester.pumpAndSettle();
  }
  return fingers;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DutySpaceFixture duty;
  final felt = <Object?>[];

  setUp(() async {
    duty = await DutySpaceFixture.open(ids: _december);
    duty.settings.calendarBookmarkedOnly.value = false;
    duty.calendar.data = CalendarMonthData(
      settled: true,
      deviceEvents: [
        for (final title in ['치과', '영화', '회식', '장보기'])
          phoneEvent(title, DateTime(2026, 12, 23)),
      ],
    );
    felt.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    closeDutySpace();
  });

  Finder cell(String spoken) => find.bySemanticsLabel(RegExp('^$spoken'));
  DutyGridMetrics metrics(WidgetTester tester) =>
      tester.widget<DutyMonthGrid>(find.byType(DutyMonthGrid).first).metrics;
  double offset(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .ancestor(
              of: find.byType(DutyMonths),
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position
      .pixels;

  testWidgets('two fingers apart make room for three names', (tester) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    final low = metrics(tester);
    expect(low.lines, 1);
    final day = tester.getCenter(cell('12월 23일'));

    final fingers = await _pinch(tester, day, from: 100, to: 140, lifts: false);
    // The week is as much higher as the fingers are farther apart, and has
    // the names that fit so far.
    expect(metrics(tester).weekHeight, closeTo(low.weekHeight * 1.4, .01));
    expect(metrics(tester).lines, 2);
    expect(duty.store.nameLines.value, 1);
    expect(felt, isEmpty);

    for (final finger in fingers) {
      await finger.up();
    }
    await tester.pumpAndSettle();
    expect(duty.store.nameLines.value, 3);
    expect(metrics(tester).lines, 3);
    expect(felt, ['HapticFeedbackType.selectionClick']);
    // Three names, and one more.
    expect(find.textContaining('+1'), findsOneWidget);
    // The day is still where the fingers were, and none was opened.
    expect(tester.getCenter(cell('12월 23일')).dy, closeTo(day.dy, 1));
    expect(offset(tester), greaterThan(50));
    expect(find.byType(DutyDaySheet), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a little farther apart is not enough', (tester) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    final low = metrics(tester);
    await _pinch(tester, tester.getCenter(cell('12월 16일')), from: 100, to: 115);
    expect(duty.store.nameLines.value, 1);
    expect(metrics(tester), low);
    expect(offset(tester), 0);
    expect(felt, isEmpty);
  });

  testWidgets('together they leave one name, and never none', (tester) async {
    duty.store.saveNameLines(3);
    await pumpDutyPage(tester, const DutyCalendarView());
    final day = tester.getCenter(cell('12월 9일'));
    await _pinch(tester, day, from: 200, to: 90);
    expect(duty.store.nameLines.value, 1);
    expect(metrics(tester).lines, 1);

    await _pinch(tester, day, from: 200, to: 60);
    expect(duty.store.nameLines.value, 1);
    expect(metrics(tester).lines, 1);
  });

  testWidgets('from dots it goes over one name to three', (tester) async {
    duty.store.saveNameLines(0);
    await pumpDutyPage(tester, const DutyCalendarView());
    final day = tester.getCenter(cell('12월 9일'));
    // And no less than the dots.
    await _pinch(tester, day, from: 200, to: 90);
    expect(duty.store.nameLines.value, 0);
    await _pinch(tester, day, from: 100, to: 112);
    expect(duty.store.nameLines.value, 1);
    await _pinch(tester, day, from: 100, to: 170);
    expect(duty.store.nameLines.value, 3);
  });

  testWidgets('one finger still turns, scrolls and opens', (tester) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    await tester.fling(find.byType(DutyMonths), const Offset(-300, 0), 1200);
    await tester.pumpAndSettle();
    final calendar = Get.find<CalendarViewController>();
    expect(calendar.currentDate.month, 1);
    calendar.showMonth(DateTime(2026, 12));
    await tester.pumpAndSettle();

    // The month as it is leaves the page a little to scroll.
    await tester.drag(find.byType(DutyMonths), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(offset(tester), greaterThan(0));

    await tester.tap(cell('12월 23일'));
    await tester.pumpAndSettle();
    expect(find.byType(DutyDaySheet), findsOneWidget);
  });

  testWidgets('a second finger does not take over a page that turns', (
    tester,
  ) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    final day = tester.getCenter(cell('12월 16일'));
    final one = await tester.startGesture(day);
    await one.moveBy(const Offset(-60, 0));
    await tester.pump();
    final two = await tester.startGesture(day + const Offset(0, 80));
    await two.moveBy(const Offset(0, 120));
    await tester.pump();
    expect(metrics(tester).lines, 1);
    await two.up();
    await one.up();
    await tester.pumpAndSettle();
    expect(duty.store.nameLines.value, 1);
  });

  testWidgets('paints with two fingers as with one', (tester) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.space.startPainting(brush: 'N');
    await tester.pumpAndSettle();
    await _pinch(tester, tester.getCenter(cell('12월 16일')), from: 60, to: 160);
    expect(duty.store.nameLines.value, 1);
    expect(metrics(tester).lines, 1);
  });

  testWidgets('a finger that goes back takes its duties with it', (
    tester,
  ) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.space.startPainting(brush: 'N');
    await tester.pumpAndSettle();
    String days() =>
        [for (var d = 13; d <= 19; d++) duty.dutyOn('2026-12-$d') ?? '-']
            .join();
    final before = days();
    Offset at(int day) => tester.getCenter(cell('12월 $day일'));

    final finger = await tester.startGesture(at(13));
    await finger.moveTo(at(19));
    await tester.pump();
    expect(days(), 'NNNNNNN');
    felt.clear();
    await finger.moveTo(at(14));
    await tester.pump();
    expect(days(), 'NN${before.substring(2)}');
    // It is felt, as the way there is.
    expect(felt, isNotEmpty);
    await finger.up();
    await tester.pumpAndSettle();
    expect(days(), 'NN${before.substring(2)}');

    duty.space.undo();
    expect(days(), before);
  });

  testWidgets('leaves the days alone while they are decorated', (tester) async {
    duty.store.saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await pumpDutyPage(tester, const DutyCalendarView());
    duty.decor.start();
    await tester.pumpAndSettle();
    await _pinch(tester, tester.getCenter(cell('12월 16일')), from: 60, to: 160);
    expect(duty.store.nameLines.value, 1);
    expect(metrics(tester).lines, 1);
    duty.decor.stop();
  });

  testWidgets('the sheet has the same sizes and tells of the fingers', (
    tester,
  ) async {
    await pumpDutyPage(tester, const DutyCalendarView());
    CalendarLayersSheet.show(tester.element(find.byType(DutyMonths)));
    await tester.pumpAndSettle();
    expect(findText('달력을 두 손가락으로 벌려도 늘어나요'), findsOneWidget);
    await tester.tap(find.text('세 줄'));
    await tester.pumpAndSettle();
    expect(metrics(tester).lines, 3);
    // Nothing was touched that would have to stay in its place.
    expect(offset(tester), 0);
    expect(findText('달력을 두 손가락으로 모아도 줄어들어요'), findsOneWidget);
  });

  testWidgets('grows on its own where things may move', (tester) async {
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: const DutyCalendarView(),
        ),
      ),
      settles: false,
    );
    await tester.pump(const Duration(seconds: 1));
    final low = metrics(tester).weekHeight;
    duty.store.saveNameLines(3);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    final between = metrics(tester).weekHeight;
    expect(between, greaterThan(low));
    await tester.pump(const Duration(milliseconds: 400));
    expect(metrics(tester).weekHeight, greaterThan(between));
    expect(metrics(tester).lines, 3);
    // Two fingers that come down on the way take over from there.
    duty.store.saveNameLines(1);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final day = tester.getCenter(cell('12월 9일'));
    final fingers = await _pinch(tester, day, from: 100, to: 300, lifts: false);
    expect(metrics(tester).lines, 3);
    for (final finger in fingers) {
      await finger.up();
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(duty.store.nameLines.value, 3);
    await tester.pumpWidget(const SizedBox());
  });
}
