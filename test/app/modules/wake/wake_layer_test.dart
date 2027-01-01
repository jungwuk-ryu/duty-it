import 'dart:async';

import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/modules/wake/views/wake_app.dart';
import 'package:duty_it/app/modules/wake/views/wake_layer.dart';
import 'package:duty_it/app/modules/wake/views/wake_view.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_wake_phone.dart';
import '../../../helpers/shown_text.dart';

void main() {
  late FakeWakePhone phone;
  late int opened;

  final call = WakeCall(
    key: '2026-12-12:WAKE',
    rings: [
      DateTime.now().toUtc().subtract(const Duration(seconds: 5)),
      DateTime.now().toUtc().add(const Duration(minutes: 5)),
    ],
    title: '데이 기상',
    text: '06:20 출발 · 07:00 시작',
    page: const WakePage(kind: WakePageKind.wake),
  );

  void phoneTest(
    String name,
    Future<void> Function(WidgetTester tester) body,
  ) => testWidgets(name, (tester) async {
    phone = FakeWakePhone();
    opened = 0;
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await body(tester);
    await tester.pumpWidget(const SizedBox());
    phone.watch.stop();
  });

  /// Longer than anything moves here but the room, which never rests.
  Future<void> settle(WidgetTester tester) async {
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  group('over the app of an iPhone', () {
    Future<void> show(WidgetTester tester) async {
      phone.watch.start();
      await tester.pumpWidget(
        WakeLayer(
          watch: phone.watch,
          onOpenRoster: () => opened++,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const TextField(),
                  Builder(
                    builder: (context) => TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => const Dialog(child: Text('대화 상자')),
                      ),
                      child: const Text('앱'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    phoneTest('nothing is to be seen of it while nothing rings', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await show(tester);
      expect(find.byType(WakeView), findsNothing);
      expect(find.semantics.byLabel('앱'), findsOne);
      await tester.tap(find.text('앱'));
      await tester.pumpAndSettle();
      expect(find.text('대화 상자'), findsOneWidget);
      handle.dispose();
    });

    phoneTest('it lies over whatever is open, and leaves it as it was', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await show(tester);
      await tester.enterText(find.byType(TextField), '쓰던 글');
      await tester.tap(find.text('앱'));
      await tester.pumpAndSettle();

      await phone.ring(call);
      await settle(tester);
      expect(findText('일어날 시간이에요'), findsOneWidget);
      expect(find.semantics.byLabel('대화 상자'), findsNothing);
      expect(find.semantics.byLabel('일어날 시간이에요'), findsOne);
      expect(tester.testTextInput.isVisible, isFalse);
      // A tap beside the card is no tap on the app.
      await tester.tapAt(const Offset(200, 400));
      await settle(tester);

      await tester.tap(find.widgetWithText(WakeButton, '끄기'));
      await settle(tester);
      await tester.tap(find.text('닫기'));
      await settle(tester);
      expect(find.byType(WakeView), findsNothing);
      expect(find.text('대화 상자'), findsOneWidget);
      expect(find.text('쓰던 글'), findsOneWidget);
      expect(opened, 0);
      handle.dispose();
    });

    phoneTest('it is there from the start where an alarm opened the app', (
      tester,
    ) async {
      await phone.ring(call, phase: WakePhase.waiting);
      await show(tester);
      await settle(tester);
      expect(findText('소리만 멈췄어요'), findsOneWidget);
    });

    phoneTest('the roster opens once it is out of the way', (tester) async {
      await phone.ring(call);
      await show(tester);
      await settle(tester);
      await tester.tap(find.widgetWithText(WakeButton, '끄기'));
      await settle(tester);
      await tester.tap(find.text('근무표 보기'));
      await settle(tester);
      expect(find.byType(WakeView), findsNothing);
      expect(opened, 1);
    });

    phoneTest('it goes when somebody turned it off elsewhere', (tester) async {
      await phone.ring(call);
      await show(tester);
      await settle(tester);
      await phone.end();
      await settle(tester);
      expect(find.byType(WakeView), findsNothing);
    });
  });

  group('over the lock screen of an Android phone', () {
    Future<void> show(WidgetTester tester) async {
      phone.watch.start();
      await tester.pumpWidget(WakeApp(watch: phone.watch));
      await settle(tester);
    }

    phoneTest('it goes once it is off', (tester) async {
      await phone.ring(call);
      await show(tester);
      expect(phone.names, isNot(contains('done')));
      await tester.tap(find.widgetWithText(WakeButton, '끄기'));
      await settle(tester);
      expect(phone.names, isNot(contains('done')));
      expect(findText('일어났어요'), findsOneWidget);
      await tester.tap(find.text('닫기'));
      await settle(tester);
      expect(phone.names, contains('done'));
    });

    phoneTest('it leads to the roster behind the lock', (tester) async {
      await phone.ring(call);
      await show(tester);
      await tester.tap(find.widgetWithText(WakeButton, '끄기'));
      await settle(tester);
      await tester.tap(find.text('근무표 보기'));
      await settle(tester);
      expect(phone.calls, contains(('open', 'dutyit://duty')));
      // Who does not unlock the phone still has the page.
      expect(find.byType(WakeCard), findsOneWidget);
    });

    phoneTest('it stays when it is still being shown while it looks', (
      tester,
    ) async {
      final busy = Completer<void>();
      phone.isBusy = busy.future;
      await phone.ring(call);
      await tester.pumpWidget(WakeApp(watch: phone.watch..start()));
      phone.watch.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await tester.pump();
      busy.complete();
      await settle(tester);
      expect(phone.names, isNot(contains('done')));
      expect(find.widgetWithText(WakeButton, '끄기'), findsOneWidget);
    });

    phoneTest('it does not stay where nothing rings', (tester) async {
      await show(tester);
      expect(phone.names, contains('done'));
    });
  });
}
