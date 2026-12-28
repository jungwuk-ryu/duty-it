import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget page(int scenes, {bool moves = true}) => MaterialApp(
    home: Column(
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

  /// How many scenes move.
  int moving(WidgetTester tester) => tester.binding.transientCallbackCount;

  testWidgets('a second calendar goes on with the frames of the first', (
    tester,
  ) async {
    await tester.pumpWidget(page(1));
    await untilRead(tester);
    expect(moving(tester), 1);

    await tester.pumpWidget(page(2));
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsNothing, reason: 'nothing to wait for');
    expect(moving(tester), 2);

    await tester.pumpWidget(page(0));
    expect(moving(tester), 0);
  });

  testWidgets('a scene that is held still does not move', (tester) async {
    await tester.pumpWidget(page(1, moves: false));
    await untilRead(tester);
    expect(moving(tester), 0);

    await tester.pumpWidget(page(1));
    expect(moving(tester), 1);
    await tester.pumpWidget(page(1, moves: false));
    expect(moving(tester), 0);
  });

  testWidgets('nothing moves under a sheet', (tester) async {
    await tester.pumpWidget(page(1));
    await untilRead(tester);
    final context = tester.element(find.byType(PixelSceneView));
    showDialog<void>(context: context, builder: (_) => const Text('위에'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(moving(tester), 0);

    Navigator.of(context).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(moving(tester), 1);
  });
}
