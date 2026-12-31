import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/duty/capture/capture_shape.dart';

/// A long line that is nearly level, as those a table is ruled with. A photo
/// tilts and bends it, so it is known by how high it is at even steps.
class TableLine {
  TableLine._(this.first, this.heights, {required this.hits});

  /// One from end to end of a picture that is [length] wide, as level as only
  /// a screen draws them.
  factory TableLine.level(double height, {required int length}) {
    final steps = math.max(1, length ~/ step);
    return TableLine._(0, List.filled(steps, height), hits: steps);
  }

  /// How wide a step is.
  static const step = 40;

  /// The step it begins in, and how high it is in the middle of each.
  final int first;
  final List<double> heights;

  /// In how many of them it was really seen.
  final int hits;

  int get last => first + heights.length - 1;
  double get left => first * step.toDouble();
  double get right => (last + 1) * step.toDouble();

  /// How high it is at [x], or would be if it went on.
  double at(double x) {
    if (heights.length == 1) return heights.single;
    final place = (x - step / 2) / step - first;
    if (place < 0) return heights.first + place * _slope(isAtEnd: false);
    final before = place.floor();
    if (before >= heights.length - 1) {
      return heights.last +
          (place - heights.length + 1) * _slope(isAtEnd: true);
    }
    return heights[before] +
        (heights[before + 1] - heights[before]) * (place - before);
  }

  /// How much it rises in a step near one of its ends.
  double _slope({required bool isAtEnd}) {
    final reach = math.min(8, heights.length - 1);
    return isAtEnd
        ? (heights.last - heights[heights.length - 1 - reach]) / reach
        : (heights[reach] - heights.first) / reach;
  }

  /// The nearly level lines on a picture whose pixels are as light as [luma].
  static List<TableLine> find(Uint8List luma, int width, int height) =>
      _LineTracer(luma, width, height).trace();
}

/// Where a step of a line may be.
class _Peak {
  const _Peak(this.height, this.rise, this.strength);

  final double height;

  /// How much it rises in the step.
  final double rise;
  final double strength;
}

/// A line that is being followed from the left.
class _Trace {
  _Trace(this.first, _Peak peak) {
    add(first, peak);
  }

  final int first;
  final places = <int>[];
  final peaks = <_Peak>[];

  void add(int place, _Peak peak) {
    places.add(place);
    peaks.add(peak);
  }

  int get last => places.last;

  /// How much it rises in a step: over some distance once there is one, as a
  /// single step says it only roughly.
  double get rise {
    final back = math.max(0, places.length - 7);
    final distance = places.last - places[back];
    if (distance < 3) {
      return medianOf([for (final peak in peaks) peak.rise]);
    }
    return (peaks.last.height - peaks[back].height) / distance;
  }

  double expectedAt(int place) => peaks.last.height + rise * (place - last);
}

class _LineTracer {
  _LineTracer(this.luma, this.width, this.height);

  final Uint8List luma;
  final int width;
  final int height;

  /// How far above and below a line its ground is, and how much darker it is.
  static const _reach = 4;
  static const _leastDepth = .035;

  static const _blur = 7;

  /// The steepest a line may be: how much it rises in a step.
  static const _steepest = 12;

  /// How much of a step has to be there.
  static const _leastCover = .72;

  List<TableLine> trace() {
    final depth = _depths();
    final steps = width ~/ TableLine.step;
    final open = <_Trace>[];
    final done = <_Trace>[];
    for (var place = 0; place < steps; place++) {
      final peaks = _peaksIn(depth, place);
      final taken = <_Peak>{};
      final nearest = sortedBy([
        for (final trace in open)
          for (final peak in peaks)
            if ((peak.height - trace.expectedAt(place)).abs() <
                3 + (place - trace.last - 1))
              (trace, peak),
      ], (pair) => (pair.$2.height - pair.$1.expectedAt(place)).abs());
      final followed = <_Trace>{};
      for (final (trace, peak) in nearest) {
        if (followed.contains(trace) || taken.contains(peak)) continue;
        trace.add(place, peak);
        followed.add(trace);
        taken.add(peak);
      }
      for (final peak in peaks) {
        if (!taken.contains(peak)) open.add(_Trace(place, peak));
      }
      open.removeWhere((trace) {
        // One that was seen for a while may be hidden for longer.
        if (place - trace.last <= math.min(5, trace.places.length)) {
          return false;
        }
        done.add(trace);
        return true;
      });
    }
    done.addAll(open);
    return [
      for (final trace in done)
        if (trace.places.length >= 4 &&
            trace.places.length >= (trace.last - trace.first + 1) * .6)
          _lineOf(trace),
    ];
  }

  static TableLine _lineOf(_Trace trace) {
    final heights = <double>[];
    for (var i = 0; i < trace.places.length; i++) {
      if (i > 0) {
        final from = trace.places[i - 1];
        final gap = trace.places[i] - from;
        for (var step = 1; step < gap; step++) {
          heights.add(
            trace.peaks[i - 1].height +
                (trace.peaks[i].height - trace.peaks[i - 1].height) *
                    step /
                    gap,
          );
        }
      }
      heights.add(trace.peaks[i].height);
    }
    return TableLine._(trace.first, heights, hits: trace.places.length);
  }

  /// The picture blurred along the lines: a dotted one becomes a whole one,
  /// and the specks of a photo fade.
  Uint8List _blurred() {
    final out = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final row = y * width;
      var sum = 0;
      for (var x = 0; x < width; x++) {
        sum += luma[row + x];
        if (x >= _blur) sum -= luma[row + x - _blur];
        if (x < _blur - 1) continue;
        out[row + x - _blur ~/ 2] = sum ~/ _blur;
      }
      for (var x = 0; x < _blur ~/ 2; x++) {
        out[row + x] = luma[row + x];
        out[row + width - 1 - x] = luma[row + width - 1 - x];
      }
    }
    return out;
  }

  /// How much darker each pixel is than what is above and below it, 0 for one
  /// that is not.
  Uint8List _depths() {
    final luma = _blurred();
    final out = Uint8List(width * height);
    for (var y = _reach; y < height - _reach; y++) {
      final row = y * width;
      final above = row - _reach * width;
      final below = row + _reach * width;
      for (var x = 0; x < width; x++) {
        final ground = math.min(luma[above + x], luma[below + x]);
        if (ground < 32) continue;
        final depth = (ground - luma[row + x]) / ground;
        if (depth >= _leastDepth) {
          out[row + x] = math.min(255, (depth * 255).round());
        }
      }
    }
    return out;
  }

  List<_Peak> _peaksIn(Uint8List depth, int place) {
    const step = TableLine.step;
    final left = place * step;
    final cover = Uint8List(height);
    final rises = Int8List(height);
    final strengths = Float32List(height);
    final offsets = Int32List(step);
    for (var rise = -_steepest; rise <= _steepest; rise++) {
      for (var x = 0; x < step; x++) {
        offsets[x] = (rise * (x + .5 - step / 2) / step).round() * width + x;
      }
      for (var y = _steepest; y < height - _steepest; y++) {
        final row = y * width + left;
        var count = 0;
        var sum = 0;
        for (var x = 0; x < step; x++) {
          final value = depth[row + offsets[x]];
          if (value == 0) continue;
          count++;
          sum += value;
        }
        if (count < step * _leastCover) continue;
        final strength = count + sum / step;
        if (strength <= strengths[y]) continue;
        strengths[y] = strength;
        cover[y] = count;
        rises[y] = rise;
      }
    }
    final peaks = <_Peak>[];
    for (var y = _steepest; y < height - _steepest; y++) {
      if (cover[y] == 0) continue;
      var isHighest = true;
      for (var near = y - _reach; near <= y + _reach && isHighest; near++) {
        if (near < 0 || near >= height || near == y) continue;
        isHighest = near < y
            ? strengths[near] < strengths[y]
            : strengths[near] <= strengths[y];
      }
      if (!isHighest) continue;
      // Between the pixels, by how strong its neighbours are.
      final above = strengths[y - 1];
      final below = strengths[y + 1];
      final bend = above - 2 * strengths[y] + below;
      final part = bend < 0 ? (above - below) / (2 * bend) : 0.0;
      peaks.add(
        _Peak(y + part.clamp(-.5, .5), rises[y].toDouble(), strengths[y]),
      );
    }
    return peaks;
  }
}
