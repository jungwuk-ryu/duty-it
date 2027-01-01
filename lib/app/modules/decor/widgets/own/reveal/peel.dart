import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A sticker that is on its way off its sheet: flat up to a line, and bent
/// around a roll from there on.
class Peel {
  Peel({required this.place, required this.part, required this.curl})
    : assert(part >= 0 && part <= 1),
      _reach = _extent(place, _along),
      _wide = _extent(place, _across);

  /// Where it sticks.
  final ui.Rect place;

  /// How much of it is off: none of it at 0, and all at 1.
  final double part;

  /// How tightly it is rolled up; 0 for not at all.
  final double curl;

  /// It comes off from its right bottom corner.
  static const _angle = 40 * math.pi / 180;
  static final _along = ui.Offset.fromDirection(_angle);
  static final _across = ui.Offset.fromDirection(_angle + math.pi / 2);

  static double _extent(ui.Rect place, ui.Offset way) =>
      (place.width * way.dx.abs() + place.height * way.dy.abs()) / 2;

  /// How far it goes from its middle, along the peel and across.
  final double _reach;
  final double _wide;

  /// Where it stops sticking.
  double get _front => _reach - 2 * _reach * part;
  double get _curvature => curl / place.longestSide;

  /// Where the back of it starts to show. What is left of the front there is
  /// too narrow to be drawn well.
  static const _edgeOn = 1.36;
  double get _turn => _curvature <= 0
      ? _reach
      : math.min(_reach, _front + _edgeOn / _curvature);

  double _angleAt(double along) => math.max(0, along - _front) * _curvature;

  /// How high it stands over the sheet, and where that seems to be.
  (ui.Offset, double height) _at(double along, double across) {
    final angle = _angleAt(along);
    var (flat, height) = (along, 0.0);
    if (angle > math.pi) {
      // Once over the roll it lies on its own back.
      flat = _front - (along - _front - math.pi / _curvature);
      height = 2 / _curvature;
    } else if (angle > 0) {
      flat = _front + math.sin(angle) / _curvature;
      height = (1 - math.cos(angle)) / _curvature;
    }
    final from = _along * flat + _across * across;
    final near = 1 + height / (5 * place.longestSide);
    return (place.center + from * near + ui.Offset(0, -.22 * height), height);
  }

  static const _steps = 28;

  /// The front of it, as far as that can be seen, to be painted with a picture
  /// of [size].
  ui.Vertices front(ui.Size size) => _strips(
    [
      -_reach,
      for (var i = 0; i <= _steps; i++) _front + (_turn - _front) * i / _steps,
    ],
    size,
    (angle) => 1 - .34 * (1 - math.cos(angle)),
  );

  /// What can be seen of its back. Null while that is nothing.
  ui.Vertices? back(ui.Size size) => _turn >= _reach
      ? null
      : _strips(
          [
            for (var i = 0; i <= _steps; i++)
              _turn + (_reach - _turn) * i / _steps,
          ],
          size,
          (angle) => angle > math.pi
              ? .94
              : .7 + .3 * math.sin(math.max(0, angle - math.pi / 2) * 1.35),
        );

  /// The shade of all that is off, as a flat shape a little lower.
  ui.Vertices? shade(ui.Size size) => part <= 0
      ? null
      : _strips(
          [
            for (var i = 0; i <= _steps; i++)
              _front + (_reach - _front) * i / _steps,
          ],
          size,
          (_) => 1,
          fall: .34,
        );

  ui.Vertices _strips(
    List<double> lines,
    ui.Size size,
    double Function(double angle) light, {
    double fall = 0,
  }) {
    final places = Float32List(lines.length * 4);
    final sources = Float32List(lines.length * 4);
    final colors = Int32List(lines.length * 2);
    for (final (i, along) in lines.indexed) {
      final grey = (light(_angleAt(along)).clamp(0.0, 1.0) * 255).round();
      for (final (k, across) in [-_wide, _wide].indexed) {
        final (at, height) = _at(along, across);
        final from = place.center + _along * along + _across * across;
        final to = i * 4 + k * 2;
        places[to] = at.dx + height * fall * .45;
        places[to + 1] = at.dy + height * fall;
        sources[to] = (from.dx - place.left) / place.width * size.width;
        sources[to + 1] = (from.dy - place.top) / place.height * size.height;
        colors[i * 2 + k] = 0xFF000000 | grey << 16 | grey << 8 | grey;
      }
    }
    return ui.Vertices.raw(
      ui.VertexMode.triangleStrip,
      places,
      textureCoordinates: sources,
      colors: colors,
    );
  }
}
