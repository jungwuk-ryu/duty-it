import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget page(int scenes, {bool moves = true, bool isShown = true}) =>
      MaterialApp(
        home: TickerMode(
          enabled: isShown,
          child: Column(
            children: [
              for (var i = 0; i < scenes; i++)
                Expanded(
                  child: PixelSceneView(
                    scene: PixelScene.snow,
                    isNight: false,
                    moves: moves,
                  ),
                ),
            ],
          ),
        ),
      );

  /// The frames are real pictures, which takes real time to read.
  Future<void> untilRead(WidgetTester tester) async {
    for (var i = 0; i < 100; i++) {
      if (find.byType(Image).evaluate().isEmpty) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    fail('the frames of the scene were never read');
  }

  /// How many scenes go on to their next picture.
  Future<int> moving(WidgetTester tester) async {
    final scenes = find.descendant(
      of: find.byType(PixelSceneView),
      matching: find.byType(CustomPaint),
    );
    final moved = <CustomPainter>{};
    final listeners = {
      for (final scene in tester.widgetList<CustomPaint>(scenes))
        if (scene.painter case final painter?)
          painter: () => moved.add(painter),
    };
    for (final MapEntry(key: painter, value: listener) in listeners.entries) {
      painter.addListener(listener);
    }
    await tester.pump(PixelScene.frameTime);
    for (final MapEntry(key: painter, value: listener) in listeners.entries) {
      painter.removeListener(listener);
    }
    return moved.length;
  }

  testWidgets('a second calendar goes on with the frames of the first', (
    tester,
  ) async {
    await tester.pumpWidget(page(1));
    await untilRead(tester);
    expect(await moving(tester), 1);

    await tester.pumpWidget(page(2));
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsNothing, reason: 'nothing to wait for');
    expect(await moving(tester), 2);

    await tester.pumpWidget(page(0));
    expect(await moving(tester), 0);
  });

  testWidgets('a scene that is held still does not move', (tester) async {
    await tester.pumpWidget(page(1, moves: false));
    await untilRead(tester);
    expect(await moving(tester), 0);

    await tester.pumpWidget(page(1));
    expect(await moving(tester), 1);
    await tester.pumpWidget(page(1, moves: false));
    expect(await moving(tester), 0);
  });

  testWidgets('nor does one on a tab nobody looks at', (tester) async {
    await tester.pumpWidget(page(1, isShown: false));
    await untilRead(tester);
    expect(await moving(tester), 0);

    await tester.pumpWidget(page(1));
    expect(await moving(tester), 1);
    await tester.pumpWidget(page(1, isShown: false));
    expect(await moving(tester), 0);
  });

  testWidgets('the display rests between two pictures', (tester) async {
    await tester.pumpWidget(page(1));
    await untilRead(tester);
    await tester.pump(PixelScene.frameTime);
    // A frame of the display is to come only once there is something new.
    for (var i = 0; i < 5; i++) {
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(await moving(tester), 1);
  });

  testWidgets('what only the top bar still covers rests', (tester) async {
    Widget page(double scrolled) => MaterialApp(
      home: Stack(
        children: [
          Positioned(
            top: -scrolled,
            left: 0,
            right: 0,
            height: 300,
            child: const PixelSceneView(
              scene: PixelScene.snow,
              isNight: false,
              moves: true,
            ),
          ),
        ],
      ),
    );
    await tester.pumpWidget(page(0));
    await untilRead(tester);
    expect(await moving(tester), 1);
    await tester.pumpWidget(page(200));
    expect(await moving(tester), 1);
    await tester.pumpWidget(page(260));
    expect(await moving(tester), 0);
  });

  testWidgets('nothing moves under a sheet', (tester) async {
    await tester.pumpWidget(page(1));
    await untilRead(tester);
    final context = tester.element(find.byType(PixelSceneView));
    showDialog<void>(context: context, builder: (_) => const Text('위에'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(await moving(tester), 0);

    Navigator.of(context).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(await moving(tester), 1);
  });
}
