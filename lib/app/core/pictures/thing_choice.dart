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
  missed,
}

/// Which of the things found on a photo somebody wants, and the way back from
/// each choice.
class ThingChoice {
  ThingChoice(this.things)
    // A single thing is most likely what the photo was taken of.
    : _chosen = things.length == 1 ? const [0] : const [];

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

  List<int> _chosen;
  final _before = <List<int>>[];

  bool get isEmpty => _chosen.isEmpty;
  bool isChosen(int index) => _chosen.contains(index);
  bool get canUndo => _before.isNotEmpty;

  void undo() => _choose(_before.removeLast());

  void toggle(int index) {
    _before.add(_chosen);
    _choose(
      isChosen(index)
          ? [
              for (final other in _chosen)
                if (other != index) other,
            ]
          : [..._chosen, index],
    );
  }

  void _choose(List<int> chosen) {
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
    for (final from in {at, ..._chosen}) {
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
    // A finger is less exact than it feels.
    for (final reach in [0, if (things.isNotEmpty) _reach(.035)]) {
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
          for (final index in _chosen) things[index].mask,
        ]);

  /// `고양이와 방석`, in the order they were chosen.
  String get summary {
    final chosen = [for (final index in _chosen) names[index]];
    return switch (chosen) {
      [final one, final other] => '$one${KoreanParticle.and(one)} $other',
      _ => chosen.join(', '),
    };
  }

  /// What to call all of it as one item of up to [most] letters. Empty where
  /// the phone does not know what it is.
  String nameWithin(int most) {
    final known = {for (final index in _chosen) ?things[index].name};
    final both = switch (known.toList()) {
      [final one, final other] => '$one${KoreanParticle.and(one)} $other',
      _ => null,
    };
    return [?both, ...known].where((name) => name.length <= most).firstOrNull ??
        '';
  }
}
