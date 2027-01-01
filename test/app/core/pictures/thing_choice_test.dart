import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:flutter_test/flutter_test.dart';

/// Something from [left], [top] up to [right], [bottom] on a photo of 200×100.
FoundThing _thing(int left, int top, int right, int bottom, [String? name]) =>
    FoundThing(
      CutMask(
        Uint8List.fromList([
          for (var y = 0; y < 100; y++)
            for (var x = 0; x < 200; x++)
              x >= left && x < right && y >= top && y < bottom ? 255 : 0,
        ]),
        width: 200,
        height: 100,
      ),
      name: name,
    );

void main() {
  // Largest first, as the phone gives them.
  final cushion = _thing(10, 40, 100, 90, '방석');
  final cat = _thing(30, 20, 70, 60, '고양이');
  final cup = _thing(150, 50, 180, 90, '컵');

  ThingChoice choice() => ThingChoice([cushion, cat, cup]);

  test('takes what is tapped, and what lies on top first', () {
    final it = choice();
    expect(it.isEmpty, isTrue);
    expect(it.mask, isNull);
    // Both are there, and the cat lies on the cushion.
    expect(it.tap(50, 50), (outcome: TapOutcome.added, thing: 1));
    expect(it.isChosen(1), isTrue);
    expect(it.isChosen(0), isFalse);
    expect(it.mask!.holds(50, 50), isTrue);
    expect(it.mask!.holds(20, 80), isFalse);
  });

  test('widens to what touches it with another tap', () {
    final it = choice()..tap(50, 50);
    expect(it.tap(50, 50), (outcome: TapOutcome.widened, thing: 0));
    expect(it.mask!.holds(20, 80), isTrue);
    // The cup stands by itself.
    expect(it.tap(50, 50), (outcome: TapOutcome.nothingLeft, thing: null));
    expect(it.tap(160, 60), (outcome: TapOutcome.added, thing: 2));
    expect(it.summary, '고양이, 방석, 컵');
  });

  test('a tap may miss by a finger, but not by more', () {
    final it = choice();
    expect(it.tap(145, 60), (outcome: TapOutcome.added, thing: 2));
    expect(it.tap(125, 10), (outcome: TapOutcome.missed, thing: null));
  });

  test('goes back one choice at a time', () {
    final it = choice()
      ..tap(50, 50)
      ..tap(50, 50)
      ..toggle(1);
    expect([for (var i = 0; i < 3; i++) it.isChosen(i)], [true, false, false]);
    it.undo();
    expect([for (var i = 0; i < 3; i++) it.isChosen(i)], [true, true, false]);
    it
      ..undo()
      ..undo();
    expect(it.isEmpty, isTrue);
    expect(it.canUndo, isFalse);
  });

  test('what somebody shows is added to what was found', () {
    final it = choice()..tap(50, 50);
    final line = _thing(110, 10, 140, 40).mask;
    it.add(MarkedPart(all: line, thing: _thing(120, 20, 130, 30).mask));
    expect(it.mask!.holds(50, 50), isTrue);
    expect(it.mask!.holds(125, 25), isTrue);
    expect(it.mask!.holds(112, 12), isFalse);
    expect(it.summary, '고양이와 직접 고른 곳');
    expect(it.nameWithin(12), '고양이');

    // All that is in the line in place of the thing, which is no step.
    expect(it.lastLine!.snaps, isTrue);
    it.snapLast(snaps: false);
    expect(it.mask!.holds(112, 12), isTrue);
    expect(it.mask!.holds(50, 50), isTrue);

    it.toggle(2);
    expect(it.lastLine, isNull);
    it
      ..undo()
      ..undo();
    expect(it.mask!.holds(112, 12), isFalse);
    expect(it.mask!.holds(50, 50), isTrue);
  });

  test('there may be nothing but what somebody shows', () {
    final it = ThingChoice(const []);
    expect(it.tap(50, 50), (outcome: TapOutcome.missed, thing: null));
    it.add(MarkedPart(all: cup.mask));
    // A touch has no line around it to take all of.
    expect(it.lastLine, isNull);
    expect(it.mask!.holds(160, 60), isTrue);
    expect((it.summary, it.nameWithin(12)), ('직접 고른 곳', ''));
  });

  test('a single thing is meant from the start', () {
    final it = ThingChoice([cup]);
    expect(it.isChosen(0), isTrue);
    // That was nobody's choice to take back.
    expect(it.canUndo, isFalse);
  });

  test('tells the same things apart', () {
    final it = ThingChoice([
      cup,
      _thing(0, 0, 9, 9),
      _thing(100, 0, 120, 20, '컵'),
      _thing(20, 0, 29, 9),
      cat,
    ]);
    expect(it.names, ['컵 1', '물건 1', '컵 2', '물건 2', '고양이']);
  });

  test('has a name for the item that fits', () {
    final it = choice()..toggle(1);
    expect(it.nameWithin(12), '고양이');
    it.toggle(0);
    expect(it.summary, '고양이와 방석');
    expect(it.nameWithin(12), '고양이와 방석');
    // Rather one of them than half a word.
    expect(it.nameWithin(6), '고양이');
    it.toggle(2);
    expect(it.nameWithin(12), '고양이');
    // What the phone does not know is not given a name.
    expect((ThingChoice([_thing(0, 0, 9, 9)])).nameWithin(12), '');
  });
}
