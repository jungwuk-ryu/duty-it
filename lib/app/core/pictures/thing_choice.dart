import 'dart:math' as math;

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';

/// Something the phone found on a photo.
class FoundThing {
  const FoundThing(this.mask, {this.name});

  final CutMask mask;

  /// What it may be. Null where the phone does not know, or we have no word
  /// for it.
  final String? name;
}

/// What came of a tap on the photo.
enum TapOutcome {
  added,

  /// A thing beside the one that was tapped came along.
  widened,

  /// There is nothing beside it that is not chosen yet.
  nothingLeft,

  /// The phone found nothing there.
  missed,
}

/// A part of the photo that somebody wants.
sealed class _Part {
  const _Part();
}

/// One of the things the phone found.
class _FoundPart extends _Part {
  const _FoundPart(this.index);

  final int index;
}

/// One that somebody showed by themselves, with a touch or a line around it.
class MarkedPart extends _Part {
  const MarkedPart({required this.all, this.thing, this.snaps = true});

  /// All that is meant at most, as the inside of a line.
  final CutMask all;

  /// The thing in there. Null where none stands out.
  final CutMask? thing;

  /// Whether it is that rather than all.
  final bool snaps;

  CutMask get mask => (snaps ? thing : null) ?? all;
}

/// What of a photo somebody wants: things found on it and parts they showed,
/// each added to those before, and the way back from each choice.
class ThingChoice {
  ThingChoice(this.things)
    // A single thing is most likely what the photo was taken of.
    : _chosen = things.length == 1 ? const [_FoundPart(0)] : const [];

  final List<FoundThing> things;

  /// What each of [things] is called beside the others.
  late final List<String> names = () {
    final names = [for (final thing in things) thing.name ?? '물건'];
    final counts = <String, int>{};
    return [
      for (final name in names)
        names.where((other) => other == name).length == 1
            ? name
            : '$name ${counts[name] = (counts[name] ?? 0) + 1}',
    ];
  }();

  List<_Part> _chosen;
  final _before = <List<_Part>>[];

  /// The found ones among them.
  Iterable<int> get _found => [
    for (final part in _chosen)
      if (part is _FoundPart) part.index,
  ];

  bool get isEmpty => _chosen.isEmpty;
  bool isChosen(int index) => _found.contains(index);
  bool get canUndo => _before.isNotEmpty;

  void undo() => _choose(_before.removeLast());

  void toggle(int index) {
    _before.add(_chosen);
    _choose(
      isChosen(index)
          ? [
              for (final part in _chosen)
                if (part is! _FoundPart || part.index != index) part,
            ]
          : [..._chosen, _FoundPart(index)],
    );
  }

  void add(MarkedPart part) {
    _before.add(_chosen);
    _choose([..._chosen, part]);
  }

  /// What was added last, if that was with a line in which there is more than
  /// the thing.
  MarkedPart? get lastLine => switch (_chosen.lastOrNull) {
    final MarkedPart part when part.thing != null && part.thing != part.all =>
      part,
    _ => null,
  };

  /// Takes the thing in the [lastLine], or all that is in there.
  void snapLast({required bool snaps}) {
    final MarkedPart(:all, :thing) = lastLine!;
    _choose([
      ..._chosen.take(_chosen.length - 1),
      MarkedPart(all: all, thing: thing, snaps: snaps),
    ]);
  }

  void _choose(List<_Part> chosen) {
    _chosen = chosen;
    _mask = null;
  }

  /// Takes the thing at a place of the photo, or, where that is chosen, what
  /// touches it. [thing] is the one that came along.
  ({TapOutcome outcome, int? thing}) tap(double x, double y) {
    final at = _thingAt(x.round(), y.round());
    if (at == null) return (outcome: TapOutcome.missed, thing: null);
    if (!isChosen(at)) {
      toggle(at);
      return (outcome: TapOutcome.added, thing: at);
    }
    for (final from in {at, ..._found}) {
      for (final (index, thing) in things.indexed) {
        if (isChosen(index) ||
            !things[from].mask.touches(thing.mask, reach: _reach(.02))) {
          continue;
        }
        toggle(index);
        return (outcome: TapOutcome.widened, thing: index);
      }
    }
    return (outcome: TapOutcome.nothingLeft, thing: null);
  }

  int _reach(double part) {
    final CutMask(:width, :height) = things.first.mask;
    return (math.max(width, height) * part).round();
  }

  int? _thingAt(int x, int y) {
    if (things.isEmpty) return null;
    // A finger is less exact than it feels.
    for (final reach in [0, _reach(.035)]) {
      // What lies on something larger is meant rather than that.
      for (var index = things.length - 1; index >= 0; index--) {
        if (things[index].mask.isNear(x, y, reach)) return index;
      }
    }
    return null;
  }

  CutMask? _mask;

  /// All that is chosen; null for nothing.
  CutMask? get mask => isEmpty
      ? null
      : _mask ??= CutMask.joined([
          for (final part in _chosen)
            switch (part) {
              _FoundPart(:final index) => things[index].mask,
              MarkedPart(:final mask) => mask,
            },
        ]);

  /// `고양이와 방석`, in the order they were chosen.
  String get summary {
    final chosen = [
      for (final index in _found) names[index],
      if (_chosen.any((part) => part is MarkedPart)) '직접 고른 곳',
    ];
    return switch (chosen) {
      [final one, final other] => '$one${KoreanParticle.and(one)} $other',
      _ => chosen.join(', '),
    };
  }

  /// What to call all of it as one item of up to [most] letters. Empty where
  /// the phone does not know what it is.
  String nameWithin(int most) {
    final known = {for (final index in _found) ?things[index].name};
    final both = switch (known.toList()) {
      [final one, final other] => '$one${KoreanParticle.and(one)} $other',
      _ => null,
    };
    return [?both, ...known].where((name) => name.length <= most).firstOrNull ??
        '';
  }
}
