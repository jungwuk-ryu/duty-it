import 'dart:async';

import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/month_days.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/duty_space.dart';
import '../../../helpers/shown_text.dart';

void main() {
  tearDown(closeDutySpace);

  late List<DateTime> picked;
  setUp(() => picked = []);

  Future<void> open(
    WidgetTester tester, {
    String first = '2026-12-10',
    String last = '2027-02-05',
    String? selected,
    String? shown,
    Map<DateTime, DayMark> marks = const {},
    List<DayPickChoice> choices = const [],
    double textScale = 1,
  }) async {
    await pumpDutyPage(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => unawaited(
            DayPickSheet.show(
              context,
              DayPickSheet(
                title: '면접',
                today: dutyDate('2026-12-29'),
                first: dutyDate(first),
                last: dutyDate(last),
                selected: selected == null ? null : dutyDate(selected),
                shown: shown == null ? null : dutyDate(shown),
                marks: marks,
                marksNote: '점은 다른 곳 면접이에요',
                choices: choices,
                onPick: picked.add,
              ),
            ),
          ),
          child: const Text('열기'),
        ),
      ),
      size: const Size(480, 1000),
      textScale: textScale,
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
  }

  Finder day(int number) => find.descendant(
    of: find.byType(MonthDay),
    matching: find.text('$number'),
  );

  testWidgets('takes the day that is tapped and closes', (tester) async {
    await open(tester);
    expect(find.text('12월'), findsOneWidget);
    await tester.tap(day(30));
    await tester.pumpAndSettle();
    expect(picked, [dutyDate('2026-12-30')]);
    expect(find.byType(DayPickSheet), findsNothing);
  });

  testWidgets('goes from month to month within its days', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('이전 달'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('12월'), findsOneWidget);
    // Before the first day there is nothing to take.
    await tester.tap(day(9), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(picked, isEmpty);

    await tester.fling(find.byType(MonthDays), const Offset(-200, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('2027년 1월'), findsOneWidget);
    await tester.tap(find.byTooltip('다음 달'));
    await tester.pumpAndSettle();
    expect(find.text('2027년 2월'), findsOneWidget);
    await tester.tap(find.byTooltip('다음 달'), warnIfMissed: false);
    await tester.fling(find.byType(MonthDays), const Offset(-200, 0), 900);
    await tester.pumpAndSettle();
    expect(find.text('2027년 2월'), findsOneWidget);
    await tester.tap(day(6), warnIfMissed: false);
    await tester.tap(day(5));
    await tester.pumpAndSettle();
    expect(picked, [dutyDate('2027-02-05')]);
  });

  testWidgets('opens where the day is, or else where it may be', (
    tester,
  ) async {
    await open(tester, selected: '2027-01-14', shown: '2026-12-30');
    expect(find.text('2027년 1월'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());

    // One out of reach leads to the closest there is.
    await open(tester, shown: '2027-05-14');
    expect(find.text('2027년 2월'), findsOneWidget);
  });

  testWidgets('tells what falls on a day already', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(
      tester,
      marks: {
        dutyDate('2027-01-14'): (color: Colors.purple, label: '이음종합병원 면접'),
      },
    );
    // Only where it is to be seen.
    expect(findText('점은 다른 곳 면접이에요'), findsNothing);
    await tester.tap(find.byTooltip('다음 달'));
    await tester.pumpAndSettle();
    expect(findText('점은 다른 곳 면접이에요'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('1월 14일.*이음종합병원 면접')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('has other ways out than a day', (tester) async {
    var cleared = 0;
    await open(
      tester,
      textScale: 1.8,
      choices: [
        (
          icon: Icons.event_busy_rounded,
          label: '아직 몰라요',
          onTap: () => cleared++,
        ),
      ],
    );
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('아직 몰라요'));
    await tester.tap(find.text('아직 몰라요'));
    await tester.pumpAndSettle();
    expect(cleared, 1);
    expect(picked, isEmpty);
    expect(find.byType(DayPickSheet), findsNothing);
  });
}
