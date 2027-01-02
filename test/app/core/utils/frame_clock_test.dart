import 'package:duty_it/app/core/utils/frame_clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// How many sixtieths are told of in a second on a display this fast, and in
  /// how many frames.
  Future<({int told, int frames})> second(WidgetTester tester, int rate) async {
    var told = 0;
    var frames = 0;
    final clock = FrameClock((sixtieths) {
      told += sixtieths;
      frames++;
    });
    await tester.pumpWidget(const SizedBox());
    clock.start();
    for (var i = 0; i < rate; i++) {
      await tester.pump(Duration(microseconds: 1000000 ~/ rate));
    }
    expect(clock.isRunning, isTrue);
    clock.stop();
    expect(clock.isRunning, isFalse);
    final before = told;
    await tester.pump(const Duration(milliseconds: 100));
    expect(told, before);
    return (told: told, frames: frames);
  }

  testWidgets('goes as fast on every display', (tester) async {
    for (final rate in [30, 60, 90, 120]) {
      final (:told, :frames) = await second(tester, rate);
      expect(told, closeTo(60, 3), reason: '$rate Hz');
      expect(frames, lessThanOrEqualTo(61), reason: '$rate Hz');
    }
  });

  testWidgets('does not catch up on all that was missed', (tester) async {
    final told = <int>[];
    await tester.pumpWidget(const SizedBox());
    final clock = FrameClock(told.add)..start();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 11));
    await tester.pump(const Duration(seconds: 2));
    expect(told.last, 3);
    clock.stop();
  });
}
