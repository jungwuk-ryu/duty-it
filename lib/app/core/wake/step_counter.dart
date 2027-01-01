import 'dart:math' as math;

/// Counts the steps of somebody who holds the phone, by how hard it is moved.
/// It asks for no leave that way, as the phone's own counter would.
class StepCounter {
  /// In g, once what holds the phone to the ground is taken out: less is no
  /// more than a hand that trembles, and with more it is being shaken.
  static const _faint = .045;
  static const _wild = 1.2;

  static const _soonest = Duration(milliseconds: 330);
  static const _latest = Duration(milliseconds: 1400);

  /// A phone that is picked up or laid down is jolted once or twice.
  static const _inARow = 3;

  double? _rest;
  double _swing = 0;
  double _peak = 0;
  double _jolt = 0;

  /// How firmly they walk. Some tread lightly, in socks.
  double _usual = 0;
  Duration? _felt;
  Duration? _stepped;
  int _row = 0;
  int _hasty = 0;
  int _steps = 0;

  int get steps => _steps;

  /// How hard it is moved [at] a time, all in all: 1 for a phone at rest.
  void add(double force, Duration at) {
    final (rest, before) = (_rest, _felt);
    _felt = at;
    final seconds = before == null ? 0 : (at - before).inMicroseconds / 1e6;
    if (rest == null || seconds < 0 || seconds > 1) {
      _rest = force;
      _swing = 0;
      return;
    }
    // The hand tilts slowly, and jitters fast. Steps lie between the two.
    final level = rest + (force - rest) * _share(seconds, .8);
    _rest = level;
    _jolt = math.max(_jolt, force - level);
    _swing += (force - level - _swing) * _share(seconds, .05);
    final firm = (_usual * .4).clamp(_faint, .2);
    if (_swing >= firm) {
      _peak = math.max(_peak, _swing);
    } else if (_peak > 0 && _swing < firm / 3) {
      if (_jolt > _wild) {
        _row = 0;
      } else {
        _usual += (_peak - _usual) * .3;
        _step(at);
      }
      _peak = 0;
      _jolt = 0;
    }
  }

  /// How far something gets in [seconds] that takes about so many [lasts].
  static double _share(num seconds, double lasts) =>
      1 - math.exp(-seconds / lasts);

  void _step(Duration at) {
    final before = _stepped;
    if (before != null && at - before < _soonest) {
      // Still the same foot. More than that is no way to walk.
      if (++_hasty > 1) _row = 0;
      return;
    }
    _hasty = 0;
    _stepped = at;
    _row = before != null && at - before <= _latest ? _row + 1 : 1;
    if (_row == _inARow) {
      _steps += _inARow;
    } else if (_row > _inARow) {
      _steps++;
    }
  }
}
