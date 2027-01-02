import 'dart:math' as math;
import 'dart:ui';

import 'package:duty_it/app/core/decor/sticker_heap.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const bag = Size(366, 560);

  /// Of all shapes: broad, high, and as long as a pen.
  List<LooseSticker> some(int count) => [
    for (var i = 0; i < count; i++)
      (
        id: 'sticker$i',
        size: switch (i % 4) {
          0 => const Size(54, 52),
          1 => const Size(38, 58),
          2 => const Size(26, 54),
          _ => const Size(60, 40),
        },
      ),
  ];

  StickerHeap heapOf(int count, {Size size = bag}) =>
      StickerHeap(size)..fill(some(count));

  void run(StickerHeap heap, double seconds) {
    for (var i = 0; i < seconds * 60; i++) {
      heap.step();
    }
  }

  /// How many steps it takes until all lie still.
  int untilRest(StickerHeap heap) {
    for (var i = 0; i < 600; i++) {
      if (heap.isResting) return i;
      heap.step();
    }
    fail('they never came to rest');
  }

  double middleOf(StickerHeap heap, double Function(Offset) part) =>
      heap.stickers.fold(0.0, (sum, each) => sum + part(each.middle)) /
      heap.stickers.length;

  void expectInside(StickerHeap heap, [Size size = bag]) {
    for (final each in heap.stickers) {
      final Offset(:dx, :dy) = each.middle;
      expect(dx, inInclusiveRange(8, size.width - 8), reason: each.id);
      expect(dy, inInclusiveRange(8 - size.height, -8), reason: each.id);
    }
  }

  test('they fall to the foot, and come to rest there', () {
    final heap = heapOf(14);
    expect(heap.isResting, isFalse);
    expect(untilRest(heap), lessThan(420));
    expectInside(heap);
    // Two layers, not a tower.
    expect(
      heap.stickers.map((each) => -each.middle.dy).reduce(math.max),
      lessThan(150),
    );
  });

  test('at rest they stay where they are', () {
    final heap = heapOf(14)..settle();
    final before = [for (final each in heap.stickers) each.middle];
    run(heap, 2);
    expect([for (final each in heap.stickers) each.middle], before);
  });

  test('they lie beside each other, not in one place', () {
    final heap = heapOf(14)..settle();
    for (final a in heap.stickers) {
      for (final b in heap.stickers) {
        if (identical(a, b)) continue;
        expect(
          (a.middle - b.middle).distance,
          greaterThan(18),
          reason: '${a.id} and ${b.id}',
        );
      }
    }
  });

  test('they roll to where the phone is held down', () {
    final heap = heapOf(14)..settle();
    heap.pull(const Offset(.9, .4));
    expect(heap.isResting, isFalse);
    untilRest(heap);
    expectInside(heap);
    expect(middleOf(heap, (at) => at.dx), greaterThan(bag.width * .6));
    final turned = heap.stickers.where((each) => each.turn.abs() > 1);
    expect(turned, isNotEmpty, reason: 'they roll, and do not only slide');

    heap.pull(const Offset(-.9, .4));
    untilRest(heap);
    expect(middleOf(heap, (at) => at.dx), lessThan(bag.width * .4));
  });

  test('upside down they fall to the top', () {
    final heap = heapOf(14)
      ..settle()
      ..pull(const Offset(0, -1));
    untilRest(heap);
    expectInside(heap);
    expect(middleOf(heap, (at) => at.dy), lessThan(-bag.height * .7));
  });

  test('a hand that trembles moves nothing, and nor does a flat table', () {
    final heap = heapOf(14)..settle();
    for (var i = 0; i < 40; i++) {
      heap.pull(Offset(.05 * math.sin(i * 1.0), 1 - .03 * math.cos(i * 1.0)));
      expect(heap.isResting, isTrue);
    }
    heap.pull(const Offset(.03, .05));
    expect(heap.isResting, isTrue);
  });

  test('a finger makes those around it hop, and no others', () {
    final heap = heapOf(14)..settle();
    final first = heap.stickers.reduce(
      (a, b) => a.middle.dx < b.middle.dx ? a : b,
    );
    final last = heap.stickers.reduce(
      (a, b) => a.middle.dx > b.middle.dx ? a : b,
    );
    final (near, far) = (first.middle, last.middle);
    expect(heap.poke(near), isTrue);
    run(heap, .1);
    expect(first.middle.dy, lessThan(near.dy - 10));
    expect((last.middle - far).distance, lessThan(3));
    untilRest(heap);
    expectInside(heap);

    expect(heap.poke(const Offset(180, -500)), isFalse);
    expect(heap.isResting, isTrue);
  });

  test('a longer month keeps them at the foot', () {
    final heap = heapOf(14)..settle();
    final before = [for (final each in heap.stickers) each.middle];
    heap.resize(const Size(366, 640));
    expect(heap.isResting, isTrue);
    heap.resize(const Size(366, 480));
    expect(heap.isResting, isTrue);
    expect([for (final each in heap.stickers) each.middle], before);

    heap.resize(const Size(300, 480));
    untilRest(heap);
    expectInside(heap, const Size(300, 480));
  });

  test('a new one falls in among those that are there', () {
    final heap = heapOf(6)..settle();
    final kept = [...heap.stickers];
    heap.fill([...some(6), (id: 'new', size: const Size(50, 50))]);
    expect(heap.stickers, hasLength(7));
    expect(heap.stickers.take(6), kept);
    expect(heap.stickers.last.middle.dy, lessThan(-bag.height));
    untilRest(heap);
    expectInside(heap);

    heap.fill(some(3));
    expect(heap.stickers, kept.take(3));
    untilRest(heap);
    expectInside(heap);
  });

  test('an empty bag has nothing to draw', () {
    final heap = StickerHeap(bag)..fill(const []);
    expect(heap.isResting, isTrue);
    expect(heap.poke(Offset.zero), isFalse);
    heap
      ..pull(const Offset(1, 0))
      ..settle();
    expect(heap.isResting, isTrue);
  });

  test('held in every way, none of them is ever lost', () {
    final heap = heapOf(28)..settle();
    final random = math.Random(3);
    for (var i = 0; i < 60; i++) {
      final way = random.nextDouble() * 2 * math.pi;
      heap.pull(Offset.fromDirection(way, .3 + random.nextDouble() * 1.9));
      if (i % 7 == 0) heap.poke(heap.stickers[i % 28].middle);
      run(heap, .4);
      expectInside(heap);
    }
  });
}
