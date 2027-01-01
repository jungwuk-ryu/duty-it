import 'package:duty_it/app/modules/duty/widgets/records/won_field.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/duty/widgets/time_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads a time typed as numbers alone', () {
    expect(TimeField.parse('0645'), 6 * 60 + 45);
    expect(TimeField.parse('645'), 6 * 60 + 45);
    expect(TimeField.parse('06:45'), 6 * 60 + 45);
    expect(TimeField.parse('7'), 7 * 60);
    expect(TimeField.parse('23'), 23 * 60);
    expect(TimeField.parse('0000'), 0);
    for (final wrong in ['', '24', '2400', '1260', '12345', '오전']) {
      expect(TimeField.parse(wrong), isNull, reason: wrong);
    }
  });

  Future<void> show(WidgetTester tester, Widget field) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(padding: const EdgeInsets.all(20), child: field),
      ),
    ),
  );

  testWidgets('puts the colon in while a time is typed', (tester) async {
    int? minute = 8 * 60;
    await show(
      tester,
      TimeField(label: '시작', minute: minute, onChanged: (v) => minute = v),
    );
    expect(find.text('08:00'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '645');
    expect(find.text('6:45'), findsOneWidget);
    expect(minute, 6 * 60 + 45);
    // Written in full once it is left.
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    expect(find.text('06:45'), findsOneWidget);
    // A fifth number does not fit in.
    await tester.enterText(find.byType(TextField), '12345');
    expect(find.text('06:45'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '9999');
    expect(minute, isNull);
  });

  testWidgets('an amount of money is typed with separators', (tester) async {
    int? won;
    await show(
      tester,
      WonField(label: '월급', won: null, onChanged: (v) => won = v),
    );
    await tester.enterText(find.byType(TextField), '3200000');
    expect(won, 3200000);
    expect(find.text('3,200,000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    expect(won, isNull);
  });

  group('a stepper', () {
    Widget row(int? value, ValueChanged<int> onChanged, {int? first}) =>
        StepperRow(
          title: '초과 근무',
          value: value,
          words: (minutes) => minutes == null ? '안 적음' : '$minutes분',
          first: first,
          max: 60,
          onChanged: onChanged,
        );

    testWidgets('goes to the next even step', (tester) async {
      int? value = 12;
      await show(
        tester,
        StatefulBuilder(
          builder: (context, setState) =>
              row(value, (next) => setState(() => value = next)),
        ),
      );
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(value, 15);
      await tester.tap(find.byIcon(Icons.remove_rounded));
      await tester.pump();
      expect(value, 10);
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.byIcon(Icons.remove_rounded));
        await tester.pump();
      }
      expect(value, 0);
    });

    testWidgets('goes on below nothing', (tester) async {
      int? value = 0;
      await show(
        tester,
        StatefulBuilder(
          builder: (context, setState) => StepperRow(
            title: '기상',
            value: value,
            words: (minutes) => '$minutes분',
            step: 10,
            min: -30,
            max: 30,
            onChanged: (next) => setState(() => value = next),
          ),
        ),
      );
      Future<List<int?>> tap(IconData icon, int times) async {
        final seen = <int?>[];
        for (var i = 0; i < times; i++) {
          await tester.tap(find.byIcon(icon));
          await tester.pump();
          seen.add(value);
        }
        return seen;
      }

      // It ends where it is told to.
      expect(await tap(Icons.remove_rounded, 4), [-10, -20, -30, -30]);
      expect(await tap(Icons.add_rounded, 4), [-20, -10, 0, 10]);
    });

    testWidgets('starts from nothing', (tester) async {
      int? value;
      await show(tester, row(value, (next) => value = next, first: 30));
      // Nothing to take away yet.
      await tester.tap(find.byIcon(Icons.remove_rounded));
      expect(value, isNull);
      await tester.tap(find.byIcon(Icons.add_rounded));
      expect(value, 30);
    });

    testWidgets('says what comes next to a screen reader', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester, row(60, (_) {}));
      expect(
        tester.getSemantics(find.byType(StepperRow)),
        matchesSemantics(
          label: '초과 근무',
          value: '60분',
          decreasedValue: '55분',
          hasDecreaseAction: true,
        ),
      );
      semantics.dispose();
    });
  });
}
