import 'dart:math' as math;

import 'package:duty_it/app/core/wake/step_counter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Counts over [seconds] of a phone that feels [force] at a time.
  int count(
    double seconds,
    double Function(double at) force, {
    double hertz = 25,
  }) {
    final counter = StepCounter();
    for (var at = 0.0; at < seconds; at += 1 / hertz) {
      counter.add(force(at), Duration(microseconds: (at * 1e6).round()));
    }
    return counter.steps;
  }

  /// Somebody who takes [pace] steps a second. Each foot is felt twice: as it
  /// comes down, and as it pushes off.
  double Function(double) walk(
    double pace, {
    double firm = .22,
    double jitter = .02,
    int seed = 1,
  }) {
    final chance = math.Random(seed);
    return (at) =>
        1 +
        firm * math.sin(2 * math.pi * pace * at) +
        firm * .35 * math.sin(4 * math.pi * pace * at + .8) +
        firm * .15 * math.sin(math.pi * pace * at + .3) +
        jitter * (chance.nextDouble() * 2 - 1);
  }

  test('counts the steps of a walk, at any pace', () {
    for (final pace in [1.3, 1.6, 1.9, 2.3]) {
      for (final firm in [.12, .22, .4]) {
        for (final hertz in [20.0, 25.0, 50.0]) {
          final steps = count(20, walk(pace, firm: firm), hertz: hertz);
          expect(
            steps,
            closeTo(20 * pace, 2),
            reason: '$pace a second, $firm g, $hertz times a second',
          );
        }
      }
    }
  });

  test('thirty steps take about as long as they do', () {
    final counter = StepCounter();
    final force = walk(1.8);
    var at = 0.0;
    while (counter.steps < 30 && at < 60) {
      counter.add(force(at), Duration(microseconds: (at * 1e6).round()));
      at += .04;
    }
    expect(at, inInclusiveRange(15, 18.5));
  });

  test('nothing moves on a table, nor in a quiet hand', () {
    final chance = math.Random(3);
    expect(count(60, (at) => 1 + .01 * chance.nextDouble()), 0);
    // It trembles, and tilts as its owner turns over.
    expect(
      count(
        60,
        (at) =>
            1 +
            .03 * math.sin(2 * math.pi * 9 * at) +
            .04 * math.sin(2 * math.pi * .2 * at),
      ),
      0,
    );
  });

  test('a phone picked up and laid down again takes no steps', () {
    double jolt(double at, double when) =>
        .5 * math.exp(-math.pow((at - when) / .06, 2));
    expect(count(12, (at) => 1 + jolt(at, 2) + jolt(at, 2.5)), 0);
    expect(count(12, (at) => 1 + jolt(at, 2) + jolt(at, 5) + jolt(at, 8)), 0);
  });

  test('shaking it is not walking', () {
    double Function(double) shake(double pace, double firm) =>
        (at) => (1 + firm * math.sin(2 * math.pi * pace * at)).abs();
    expect(count(20, shake(2.6, 2.4)), 0);
    expect(count(20, shake(5, 2)), 0);
    expect(count(20, shake(7, 1)), 0);
  });

  test('goes on after a pause', () {
    final on = walk(1.8);
    final counter = StepCounter();
    void feel(double from, double to, double Function(double) force) {
      for (var at = from; at < to; at += .04) {
        counter.add(force(at), Duration(microseconds: (at * 1e6).round()));
      }
    }

    feel(0, 6, on);
    final first = counter.steps;
    expect(first, closeTo(11, 2));
    feel(6, 20, (_) => 1);
    expect(counter.steps, closeTo(first, 1));
    // Nothing was felt at all for a while.
    feel(40, 46, on);
    expect(counter.steps, closeTo(2 * first, 3));
  });
}
