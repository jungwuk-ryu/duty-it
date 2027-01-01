import 'dart:math' as math;
import 'dart:typed_data';

/// The light somebody gets up to.
enum WakeLight {
  /// Before work: the lamp goes on, and behind the city the day begins.
  dawn(
    asleep: [
      0x080D2A, 0x0B1233, 0x0F183F, 0x141F4D, 0x19275B, //
      0x202F69, 0x293A78, 0x354786, 0x455693, 0x57669F,
    ],
    awake: [
      0x16245C, 0x1C2E6C, 0x24397C, 0x2F478C, 0x40589B, //
      0x5A6BA8, 0x7F7FB0, 0xB08FAE, 0xE2A196, 0xFFC58A,
    ],
  ),

  /// Before the first night: the lamp goes on, and the city has its lights on.
  dusk(
    asleep: [
      0x0D1130, 0x11163C, 0x171C49, 0x1E2356, 0x282B64, //
      0x353471, 0x47407D, 0x5E4E86, 0x7A5E8C, 0x9A7190,
    ],
    awake: [
      0x0F1436, 0x141A44, 0x1B2252, 0x232A60, 0x2F346F, //
      0x3F3F7D, 0x554C89, 0x705C90, 0x906D95, 0xB3828F,
    ],
  ),

  /// After a night: the heavy curtains open.
  day(
    asleep: [
      0x1F5F9F, 0x2768A9, 0x3072B2, 0x3B7DBB, 0x4889C4, //
      0x5897CD, 0x6CA6D6, 0x83B6DE, 0x9FC8E6, 0xBFDCEE,
    ],
    awake: [
      0x2566A8, 0x2D70B2, 0x377BBB, 0x4387C4, 0x5294CD, //
      0x65A3D6, 0x7CB3DF, 0x97C4E7, 0xB6D6EE, 0xD7E8F3,
    ],
  );

  const WakeLight({required this.asleep, required this.awake});

  /// [time] is of the clock on the wall.
  factory WakeLight.at(DateTime time) => switch (time.hour) {
    >= 17 => dusk,
    >= 8 => day,
    _ => dawn,
  };

  /// The bands of the sky from above. Up there it stays dark: that is where
  /// the time is written.
  final List<int> asleep;
  final List<int> awake;
}

/// What the picture is made of, dark and light.
enum _Stuff {
  // Out of the window.
  hills(0x1A2656, 0x6B6C9C, isOutside: true),
  farHouse(0x16214E, 0x56608F, isOutside: true),
  house(0x111A42, 0x414D7C, isOutside: true),
  nearHouse(0x0A1130, 0x273057, isOutside: true),
  darkWindow(0x1C2856, 0x53608E, isOutside: true),
  hospital(0x2A3566, 0x8C93B4, isOutside: true),
  hospitalRoof(0x222C5A, 0x727BA2, isOutside: true),
  litWindow(0xFFC66B, 0xFFE0A0),
  soonLitWindow(0x1C2856, 0xFFD488),
  wardWindow(0xBFE0FF, 0xE8F6FF),
  heart(0xFF7D73, 0xFF9A8C),
  // The room. From here on nothing falls behind the window.
  frame0(0x1B2148, 0x7A4D45),
  frame1(0x262D5A, 0xA56B58),
  frame2(0x353D70, 0xCF9270),
  frame3(0x48528A, 0xF0BD90),
  sill0(0x171C40, 0x6B3F38),
  sill1(0x222852, 0x92594A),
  sill2(0x343B6C, 0xC58562),
  sill3(0x4A5387, 0xEAB07E),
  sill4(0x5A649A, 0xFFD3A0),
  wall0(0x12173A, 0x4A3142),
  wall1(0x161B41, 0x573A4A),
  wall2(0x1B2149, 0x664653),
  // What stands on the sill. The curtains hang behind it.
  leaf0(0x1A2A4A, 0x2C5A45),
  leaf1(0x24395C, 0x3F7D56),
  leaf2(0x32507A, 0x66A868),
  leaf3(0x456896, 0x9ACB80),
  pot0(0x3A3564, 0xA9553F),
  pot1(0x4D4778, 0xD07A56),
  pot2(0x625C90, 0xF0A478),
  lamp0(0x3A3F6C, 0xB98A5C),
  lamp1(0x505688, 0xF3CF90),
  lamp2(0x676E9F, 0xFFF0C4),
  lamp3(0x7D85B3, 0xFFFBE6),
  mug0(0x3B4478, 0xB7A7A4),
  mug1(0x55609A, 0xEADFD6),
  mug2(0x6F7AB2, 0xFFFAF0),
  badge0(0x46508A, 0xB8BCCB),
  badge1(0x7F8ABF, 0xF7F8FC),
  badge2(0x5A4A80, 0xD96A5E),
  badge3(0x39426F, 0x5A5F72),
  badge4(0x6B6394, 0xF1B79A);

  const _Stuff(this.dark, this.light, {this.isOutside = false});

  final int dark;
  final int light;
  final bool isOutside;

  /// The sky has the first ten.
  int get id => 12 + index;
}

/// A window at the hour somebody gets up, with 콩이 asleep on the sill. It gets
/// light and wakes up with them. Drawn dot by dot, a few times a second.
class WakeRoom {
  WakeRoom(this.light, {this.snows = false}) {
    _build();
  }

  static const width = 201;
  static const height = 437;

  /// Where the sill is.
  static const _sill = 258;

  final WakeLight light;
  final bool snows;

  /// What each dot is of.
  final _stuff = Uint8List(width * height);
  final _dots = Uint32List(width * height);
  final _colors = Uint32List(12 + _Stuff.values.length);

  static int _imul(int a, int b) => (a * b).toSigned(32);

  /// The same number between 0 and 1 for the same three.
  static double _chance(int x, int y, [int seed = 0]) {
    var hash =
        _imul(x, 374761393) ^ _imul(y, 668265263) ^ _imul(seed, 1274126177);
    hash = _imul(hash ^ ((hash & 0xFFFFFFFF) >> 13), 1274126177);
    hash = (hash ^ ((hash & 0xFFFFFFFF) >> 16)).toSigned(32);
    return ((hash * 2654435761.0).toInt() & 0xFFFFFFFF) / 4294967296;
  }

  static double _ease(double at) => at <= 0
      ? 0
      : at >= 1
      ? 1
      : at * at * (3 - 2 * at);

  /// Chance that changes softly from place to place.
  static double _noise(double x, double y, [int seed = 0]) {
    final (left, top) = (x.floor(), y.floor());
    final (across, down) = (_ease(x - left), _ease(y - top));
    final a = _chance(left, top, seed);
    final b = _chance(left + 1, top, seed);
    final c = _chance(left, top + 1, seed);
    final d = _chance(left + 1, top + 1, seed);
    return (a + (b - a) * across) * (1 - down) + (c + (d - c) * across) * down;
  }

  /// [from] with so much of [to] in it.
  static int mix(int from, int to, double part) {
    if (part <= 0) return from;
    if (part >= 1) return to;
    int channel(int shift) =>
        ((from >> shift & 255) * (1 - part) + (to >> shift & 255) * part + .5)
            .floor() <<
        shift;
    return channel(16) | channel(8) | channel(0);
  }

  // Lines of dots drawn over each other, so that bands run into one another.
  static const _weave = [
    [.0, .5],
    [.75, .25],
  ];

  void _put(num x, num y, int id) {
    final (column, row) = (x.toInt(), y.toInt());
    if (column < 0 || row < 0 || column >= width || row >= height) return;
    _stuff[row * width + column] = id;
  }

  void _fill(int x, int y, int w, int h, _Stuff stuff) {
    for (var row = y; row < y + h; row++) {
      for (var column = x; column < x + w; column++) {
        _put(column, row, stuff.id);
      }
    }
  }

  void _build() {
    _buildSky();
    _buildCity();
    _buildWindow();
    _buildThings();
  }

  void _buildSky() {
    const top = 18;
    const band = (_sill - 24 - top) / 10;
    const weave = [
      [.12, .62],
      [.87, .37],
    ];
    for (var y = 0; y < _sill; y++) {
      for (var x = 0; x < width; x++) {
        final at = (y - top + (_noise(x * .03, y * .012, 5) - .5) * 15) / band;
        var id = at.floor();
        final rest = at - id;
        if (rest > .52 && (rest - .52) / .48 > weave[y & 1][x & 1]) id++;
        _put(x, y, id.clamp(0, 9));
      }
    }
  }

  void _house(
    int x,
    int w,
    int y,
    _Stuff stuff,
    double lit,
    int seed, {
    bool hasTank = false,
  }) {
    _fill(x, y, w, _sill - y, stuff);
    if (hasTank) _fill(x + (w >> 1) - 1, y - 4, 3, 4, stuff);
    for (var row = y + 4; row < _sill - 4; row += 5) {
      for (var column = x + 2; column < x + w - 2; column += 4) {
        final chance = _chance(column, row, seed);
        _fill(
          column,
          row,
          2,
          2,
          chance < lit
              ? _Stuff.litWindow
              : chance < lit + .22
              ? _Stuff.soonLitWindow
              : _Stuff.darkWindow,
        );
      }
    }
  }

  void _buildCity() {
    for (var x = 0; x < width; x++) {
      final hill =
          (_noise(x * .032 + 4, 2, 8) * 22 + _noise(x * .11, 1, 3) * 5 + .5)
              .floor();
      for (var y = 218 - hill; y < _sill; y++) {
        _put(x, y, _Stuff.hills.id);
      }
    }
    _house(16, 17, 206, _Stuff.farHouse, .10, 3, hasTank: true);
    _house(36, 13, 212, _Stuff.farHouse, .12, 4);
    _house(58, 16, 203, _Stuff.farHouse, .1, 5, hasTank: true);
    _house(168, 18, 206, _Stuff.farHouse, .12, 6);
    _house(84, 14, 209, _Stuff.farHouse, .12, 15);
    _house(24, 18, 218, _Stuff.house, .16, 7);
    _house(45, 21, 212, _Stuff.house, .14, 8, hasTank: true);
    _house(70, 17, 219, _Stuff.house, .16, 9);
    _house(160, 14, 221, _Stuff.house, .2, 10);

    // A hospital, awake all night.
    _fill(108, 197, 47, _sill - 197, _Stuff.hospital);
    _fill(106, 195, 51, 3, _Stuff.hospitalRoof);
    _fill(122, 183, 19, 12, _Stuff.hospitalRoof);
    for (final (x, y, w) in const [
      (127, 185, 3),
      (133, 185, 3),
      (126, 186, 11),
      (126, 187, 11),
      (127, 188, 9),
      (128, 189, 7),
      (129, 190, 5),
      (130, 191, 3),
      (131, 192, 1),
    ]) {
      _fill(x, y, w, 1, _Stuff.heart);
    }
    for (var y = 202; y < _sill - 10; y += 6) {
      for (var x = 112; x < 151; x += 5) {
        _fill(
          x,
          y,
          3,
          3,
          _chance(x, y, 21) < .62
              ? _Stuff.wardWindow
              : _chance(x, y, 22) < .5
              ? _Stuff.litWindow
              : _Stuff.darkWindow,
        );
      }
    }
    _fill(125, _sill - 11, 13, 11, _Stuff.wardWindow);
    _fill(131, _sill - 11, 1, 11, _Stuff.hospital);

    _house(12, 13, 232, _Stuff.nearHouse, .24, 11);
    _house(56, 15, 231, _Stuff.nearHouse, .2, 12);
    _house(90, 13, 234, _Stuff.nearHouse, .24, 13);
    _house(174, 14, 228, _Stuff.nearHouse, .2, 14);
    for (var x = 0; x < width; x++) {
      final trees = (_noise(x * .16, 7, 31) * 6 + 3 + .5).floor();
      for (var y = _sill - trees; y < _sill; y++) {
        if (_stuff[y * width + x] != _Stuff.wardWindow.id) {
          _put(x, y, _Stuff.nearHouse.id);
        }
      }
    }
  }

  void _bar(int x, int y, int w, int h) {
    _fill(x, y, w, h, _Stuff.frame1);
    if (w > h) {
      _fill(x, y, w, 1, _Stuff.frame3);
      _fill(x, y + h - 1, w, 1, _Stuff.frame0);
    } else {
      _fill(x, y, 1, h, _Stuff.frame0);
      _fill(x + w - 1, y, 1, h, _Stuff.frame2);
    }
  }

  void _buildWindow() {
    _fill(0, 0, 9, _sill, _Stuff.wall1);
    _fill(width - 9, 0, 9, _sill, _Stuff.wall1);
    _bar(9, 0, 4, _sill);
    _fill(width - 13, 0, 4, _sill, _Stuff.frame1);
    _fill(width - 13, 0, 1, _sill, _Stuff.frame2);
    _fill(width - 10, 0, 1, _sill, _Stuff.frame0);
    _bar(13, 176, width - 26, 4);
    _fill(99, 180, 3, _sill - 180, _Stuff.frame1);
    _fill(99, 180, 1, _sill - 180, _Stuff.frame2);
    _fill(101, 180, 1, _sill - 180, _Stuff.frame0);

    _fill(0, _sill, width, 2, _Stuff.sill4);
    _fill(0, _sill + 2, width, 5, _Stuff.sill3);
    for (var x = 0; x < width; x++) {
      if (_chance(x >> 3, 1, 6) < .4) _put(x, _sill + 4, _Stuff.sill2.id);
    }
    _fill(0, _sill + 7, width, 2, _Stuff.sill1);
    _fill(0, _sill + 9, width, 4, _Stuff.sill2);
    _fill(0, _sill + 13, width, 1, _Stuff.sill0);

    _fill(0, _sill + 14, width, height - _sill - 14, _Stuff.wall1);
    _fill(0, _sill + 14, width, 4, _Stuff.wall0);
    for (var x = 14; x < width; x += 29) {
      _fill(x, _sill + 30, 1, height, _Stuff.wall0);
      _fill(x + 1, _sill + 30, 1, height, _Stuff.wall2);
    }
    _fill(0, _sill + 28, width, 2, _Stuff.wall2);
  }

  void _leaf(int x, int y, double lean, int length) {
    for (var step = 0; step < length; step++) {
      final at = step / length;
      final half = (math.sin(at * math.pi) * 2.4 + .6 + .5).floor();
      final column = x + lean * step;
      final row = y - step * 1.35 + at * at * 6;
      for (var side = -half; side <= half; side++) {
        _put(
          (column + side * .8 + .5).floor(),
          (row + side * .35 + .5).floor(),
          (side < -1
                  ? _Stuff.leaf1
                  : side < 1
                  ? _Stuff.leaf2
                  : _Stuff.leaf3)
              .id,
        );
      }
    }
  }

  void _buildThings() {
    _leaf(33, _sill - 12, -.72, 13);
    _leaf(35, _sill - 12, .78, 12);
    _leaf(33, _sill - 13, -.25, 17);
    _leaf(35, _sill - 13, .34, 18);
    _leaf(34, _sill - 12, .04, 21);
    _fill(27, _sill - 10, 15, 3, _Stuff.pot2);
    _fill(27, _sill - 8, 15, 1, _Stuff.pot1);
    _fill(28, _sill - 7, 13, 8, _Stuff.pot1);
    _fill(38, _sill - 7, 3, 8, _Stuff.pot0);
    _fill(29, _sill + 1, 11, 2, _Stuff.pot0);
    _fill(30, _sill - 6, 1, 6, _Stuff.pot2);

    _fill(66, _sill - 2, 13, 3, _Stuff.lamp0);
    _fill(66, _sill - 2, 13, 1, _Stuff.lamp1);
    _fill(71, _sill - 17, 3, 15, _Stuff.lamp0);
    _fill(71, _sill - 17, 1, 15, _Stuff.lamp1);
    for (final (row, (x, w)) in const [
      (69, 7),
      (66, 13),
      (64, 17),
      (63, 19),
      (62, 21),
      (62, 21),
      (62, 21),
      (63, 19),
    ].indexed) {
      final y = _sill - 27 + row;
      _fill(
        x,
        y,
        w,
        1,
        row < 2
            ? _Stuff.lamp3
            : row < 5
            ? _Stuff.lamp2
            : _Stuff.lamp1,
      );
      _fill(x + w - 3, y, 3, 1, row < 3 ? _Stuff.lamp1 : _Stuff.lamp0);
    }

    _fill(142, _sill - 9, 11, 11, _Stuff.mug1);
    _fill(142, _sill - 9, 2, 11, _Stuff.mug2);
    _fill(150, _sill - 9, 3, 11, _Stuff.mug0);
    _fill(142, _sill - 9, 11, 1, _Stuff.mug2);
    _fill(153, _sill - 7, 3, 1, _Stuff.mug1);
    _fill(155, _sill - 6, 1, 4, _Stuff.mug0);
    _fill(153, _sill - 2, 3, 1, _Stuff.mug0);
    for (final (x, y, w) in const [
      (145, -6, 2),
      (148, -6, 2),
      (145, -5, 5),
      (146, -4, 3),
      (147, -3, 1),
    ]) {
      _fill(x, _sill + y, w, 1, _Stuff.badge2);
    }

    // The badge, on the handle of the window.
    _fill(170, 181, 1, 3, _Stuff.frame3);
    for (var y = 184; y < 206; y++) {
      final half = ((206 - y) * .14 + .5).floor();
      _put(170 - half, y, _Stuff.badge2.id);
      _put(171 + half, y, _Stuff.badge2.id);
    }
    _fill(164, 206, 14, 19, _Stuff.badge1);
    _fill(164, 206, 14, 1, _Stuff.badge0);
    _fill(164, 224, 14, 1, _Stuff.badge0);
    _fill(168, 207, 6, 1, _Stuff.badge3);
    _fill(164, 209, 14, 3, _Stuff.badge2);
    _fill(167, 214, 6, 5, _Stuff.badge4);
    _fill(168, 213, 4, 1, _Stuff.badge3);
    for (final (x, w) in const [(166, 1), (168, 2), (171, 1), (173, 2)]) {
      _fill(x, 221, w, 3, _Stuff.badge3);
    }
    _fill(176, 221, 1, 3, _Stuff.badge3);
  }

  /// Whether something is out of the window at a place: there it can be seen
  /// in front of the sky, and of nothing nearer.
  int? _behind(num x, num y) {
    final (column, row) = (x.toInt(), y.toInt());
    if (column <= 12 || column >= width - 13 || row < 0 || row >= _sill) {
      return null;
    }
    return _stuff[row * width + column];
  }

  void _dot(num x, num y, int color) {
    final (column, row) = (x.toInt(), y.toInt());
    if (column < 0 || row < 0 || column >= width || row >= height) return;
    _dots[row * width + column] = 0xFF000000 | color;
  }

  /// A dot in the sky, over [band] of it.
  void _inSky(num x, num y, int Function(int band) color) {
    final band = _behind(x, y);
    if (band != null && band < 10) _dot(x, y, color(band));
  }

  /// The room [seconds] on, with somebody so far out of bed: 0 is asleep, and
  /// 1 awake. One `0xAARRGGBB` for each dot, valid until the next call.
  Uint32List draw(double progress, double seconds) {
    final isDay = light == WakeLight.day;
    final up = _ease(progress);
    final lamp = isDay ? 0.0 : _ease((progress - .35) / .65);
    _paint(progress, seconds, up, lamp);
    if (!isDay) _drawStars(seconds, up);
    _drawClouds(seconds);
    if (snows) _drawSnow(seconds);
    final open = isDay ? up : .62 + .38 * up;
    final curtain = 100.5 + (16 - 100.5) * open;
    _drawCurtains(curtain, seconds, isDay ? up : lamp * .95);
    _drawDog(progress, seconds, isDay ? .25 + up * .75 : .24 + lamp * .76);
    if (up > .6) _drawSteam(seconds);
    if (lamp > 0) _shine(lamp, curtain);
    if (isDay && up > .05) _letSunIn(up);
    return _dots;
  }

  void _paint(double progress, double seconds, double up, double lamp) {
    final isDay = light == WakeLight.day;
    for (var band = 0; band < 10; band++) {
      _colors[band] = mix(light.asleep[band], light.awake[band], up);
    }
    for (final stuff in _Stuff.values) {
      var color = switch (stuff) {
        _ when stuff.isOutside => mix(stuff.dark, stuff.light, switch (light) {
          WakeLight.day => 1,
          WakeLight.dusk => .1 + up * .08,
          WakeLight.dawn => up * .62,
        }),
        _Stuff.soonLitWindow =>
          isDay
              ? 0x8FA9C8
              : mix(stuff.dark, stuff.light, _ease((progress - .3) * 2.2)),
        _Stuff.litWindow => isDay ? 0x9DB8D6 : stuff.dark,
        _Stuff.wardWindow => isDay ? 0xC9DCEC : stuff.dark,
        _Stuff.heart => mix(
          0xE85A50,
          stuff.light,
          .5 + .5 * math.sin(seconds * 2.2),
        ),
        _ => mix(
          stuff.dark,
          stuff.light,
          isDay ? .1 + up * .8 : lamp * .92 + up * .05,
        ),
      };
      if (isDay && stuff.isOutside) color = mix(color, 0xA9C6E2, .42);
      _colors[stuff.id] = color;
    }
    for (var at = 0; at < _dots.length; at++) {
      _dots[at] = 0xFF000000 | _colors[_stuff[at]];
    }
  }

  void _drawStars(double seconds, double up) {
    for (var star = 0; star < 46; star++) {
      final shine = .35 + .65 * math.sin(seconds * .9 + star * 1.7).abs();
      _inSky(
        14 + _chance(star, 1, 40) * 173,
        6 + _chance(star, 2, 40) * 150,
        (band) => mix(
          _colors[band],
          0xFFFFFF,
          (_chance(star, 3, 40) < .3 ? .95 : .55) * shine * (1 - up * .8),
        ),
      );
    }
    for (var y = -8; y <= 8; y++) {
      for (var x = -8; x <= 8; x++) {
        final isShadow = (x + 4) * (x + 4) + (y + 2) * (y + 2) < 46;
        if (x * x + y * y >= 60 || isShadow) continue;
        _inSky(
          158 + x,
          40 + y,
          (band) => mix(0xFFF2CF, _colors[band], up * .55),
        );
      }
    }
    // The light of a plane.
    final across = (seconds * 5) % 260 - 30;
    if ((seconds * 2.5).floor().isOdd) {
      _inSky(across, 86 - across * .08, (_) => 0xFF8D80);
    }
  }

  void _drawClouds(double seconds) {
    final isDay = light == WakeLight.day;
    for (final (cloud, (top, length)) in const [
      (64, 44),
      (150, 60),
      (164, 38),
      (112, 30),
    ].indexed) {
      final left =
          (_chance(cloud, 9, 3) * 230 + seconds * (1.1 + cloud * .35)) % 270 -
          50;
      for (var y = 0; y < 7; y++) {
        for (var x = 0; x < length; x++) {
          final thick =
              math.sin(x / length * math.pi) * (1 - (y - 4).abs() / 5) -
              _noise(x * .2, y * .5 + cloud * 9, cloud) * .55;
          if (thick <= .12) continue;
          _inSky(
            left + x,
            top + y,
            (band) => mix(
              _colors[band],
              isDay ? 0xFFFFFF : _colors[math.min(9, band + 3)],
              isDay ? .5 : .42,
            ),
          );
        }
      }
    }
  }

  void _drawSnow(double seconds) {
    final isDay = light == WakeLight.day;
    for (var flake = 0; flake < 54; flake++) {
      final speed = 6 + _chance(flake, 2, 50) * 9;
      final y = (_chance(flake, 1, 50) * _sill + seconds * speed) % _sill;
      final x =
          13 +
          (_chance(flake, 3, 50) * 176 +
                  math.sin(seconds * .7 + flake) * 4 +
                  seconds * 1.4) %
              176;
      final behind = _behind(x, y);
      if (behind == null || behind >= _Stuff.frame0.id) continue;
      _dot(
        x,
        y,
        mix(
          _colors[math.min(9, y ~/ 26)],
          0xFFFFFF,
          isDay ? .8 : .55 + .35 * _chance(flake, 4, 50),
        ),
      );
    }
  }

  static const _nightCurtain = [
    [0x1C2148, 0x262C59, 0x32396C, 0x424A82],
    [0x9C5450, 0xC0705F, 0xDF9075, 0xF8B991],
  ];
  static const _dayCurtain = [
    [0x232A4A, 0x2C3458, 0x374068, 0x46507C],
    [0x8D97B4, 0xB2BBD2, 0xD4DBE9, 0xF3F6FB],
  ];

  void _drawCurtains(double curtain, double seconds, double lit) {
    final isDay = light == WakeLight.day;
    final [dark, bright] = isDay ? _dayCurtain : _nightCurtain;
    final folds = [
      for (var fold = 0; fold < 4; fold++) mix(dark[fold], bright[fold], lit),
    ];
    final bottom = isDay ? _sill : _sill + 36;
    for (var y = 0; y < bottom; y++) {
      final wide =
          curtain +
          math.sin(y * .021 + seconds * .7) *
              (1.2 + y * .006) *
              (curtain > 90 ? .25 : 1);
      for (var side = 0; side < 2; side++) {
        final sway = math.sin(y * .018 + seconds * .6 + side) * .9 + side * 2;
        for (var x = 0; x < wide; x++) {
          final wave = math.sin(x / wide * 6.2 * 6.283 + sway);
          var fold = ((wave + 1) * 1.55 + _weave[y & 1][x & 1] * .5).floor();
          if (x > wide - 3) fold = 3;
          if (y > bottom - 4) fold = 0;
          final column = side == 0 ? x : width - 1 - x;
          final stuff = _stuff[y * width + column];
          final isBehind =
              isDay && stuff >= _Stuff.leaf0.id && stuff <= _Stuff.mug2.id;
          if (!isBehind) _dot(column, y, folds[fold.clamp(0, 3)]);
        }
      }
    }
  }

  static const _dogLeft = 92;

  void _drawDog(double progress, double seconds, double lit) {
    int tone(int color) => mix(mix(color, 0x1A2150, .64), color, lit);
    void stamp(WakeDog dog, int top) {
      final dots = dog.dots;
      for (var y = 0; y < WakeDog.height; y++) {
        for (var x = 0; x < WakeDog.width; x++) {
          final color = dots[y * WakeDog.width + x];
          if (color != 0) _dot(_dogLeft + x, top + y, tone(color));
        }
      }
    }

    if (progress > .86) {
      // A few hops for having made it.
      final hop = progress < .98
          ? (math.sin(seconds * 7).abs() * 4).toInt()
          : 0;
      final wag = (seconds * 6).floor() % 2;
      for (final (x, y) in [
        (30, -6),
        (31, -7),
        (32, -8 - wag),
        (33, -9 - wag),
        (33 - wag, -10 - wag),
      ]) {
        final (column, row) = (_dogLeft + x, _sill + y - hop);
        _dot(column, row, tone(WakeDog.outline));
        _dot(column - 1, row, tone(WakeDog.fur));
        _dot(column + 1, row + 1, tone(WakeDog.outline));
      }
      stamp(
        math.sin(seconds * 1.3) > .97 ? WakeDog.blinking : WakeDog.sitting,
        _sill - 29 - hop,
      );
      return;
    }
    final breathes = math.sin(seconds * 1.7) > 0;
    stamp(
      progress > .55
          ? breathes
                ? WakeDog.stirringIn
                : WakeDog.stirringOut
          : breathes
          ? WakeDog.sleepingIn
          : WakeDog.sleepingOut,
      _sill - 29,
    );
    if (progress >= .4) return;
    for (var z = 0; z < 3; z++) {
      final at = (seconds * .42 + z / 3) % 1;
      final left = _dogLeft + 1 - at * 10 + math.sin(at * 7) * 2;
      final top = _sill - 15 - at * 30;
      final color = mix(tone(0xE6ECFF), _colors[5], at * .75);
      for (final (x, y) in at > .5 ? _largeZ : _smallZ) {
        _dot(left + x, top + y, color);
      }
    }
  }

  static const _smallZ = [
    (0, 0), (1, 0), (2, 0), (1, 1), (0, 2), (1, 2), (2, 2), //
  ];
  static const _largeZ = [
    (0, 0), (1, 0), (2, 0), (3, 0), (2, 1), //
    (1, 2), (0, 3), (1, 3), (2, 3), (3, 3),
  ];

  void _drawSteam(double seconds) {
    for (var puff = 0; puff < 7; puff++) {
      final at = (seconds * .35 + puff / 7) % 1;
      _dot(
        147 + math.sin(at * 6 + puff) * 2.4,
        _sill - 11 - at * 17,
        mix(0xFFFFFF, _colors[5], .35 + at * .6),
      );
    }
  }

  void _shine(double lamp, double curtain) {
    const left = 72;
    const top = _sill - 20;
    const reach = 128;
    for (
      var y = math.max(0, top - reach);
      y < math.min(height, top + reach);
      y++
    ) {
      final down = (y - top) * 1.05;
      for (var x = 0; x < width; x++) {
        final far = math.sqrt((x - left) * (x - left) + down * down);
        if (far > reach) continue;
        final at = y * width + x;
        final isGlass =
            _stuff[at] < _Stuff.frame0.id && x > curtain && x < width - curtain;
        final steps =
            ((1 - far / reach) * (isGlass ? 1.7 : 4.2) * lamp +
                    _weave[y & 1][x & 1])
                .floor();
        if (steps <= 0) continue;
        _dots[at] =
            0xFF000000 |
            mix(
              _dots[at] & 0xFFFFFF,
              far < 16 ? 0xFFF1C9 : 0xFFB56A,
              math.min(.62, steps * .085),
            );
      }
    }
  }

  void _letSunIn(double up) {
    for (var y = _sill; y < height; y++) {
      for (var x = 20; x < width - 20; x++) {
        final beam = x - (y - _sill) * .32;
        if (beam <= 34 || beam >= 150 || (beam / 2).floor() == 47) continue;
        final at = y * width + x;
        _dots[at] =
            0xFF000000 |
            mix(
              _dots[at] & 0xFFFFFF,
              0xFFF2CF,
              up * (y < _sill + 14 ? .3 : .16),
            );
      }
    }
  }
}

/// 콩이, as it sleeps and as it sits. Zero where there is nothing of it.
class WakeDog {
  WakeDog._(this.dots);

  static const width = 40;
  static const height = 32;

  static const outline = 0x4A3026;
  static const fur = 0xFFF3DC;
  static const _shade = 0xE6CDA6;
  static const _ear = 0xD9A066;
  static const _earShade = 0xB97C48;
  static const _eye = 0x2B1A15;
  static const _nose = 0x3A231B;
  static const _cheek = 0xF4A79D;
  static const _gleam = 0xFFFFFF;

  static final sleepingOut = WakeDog._lying(0);
  static final sleepingIn = WakeDog._lying(1);
  static final stirringOut = WakeDog._lying(0, looks: true);
  static final stirringIn = WakeDog._lying(1, looks: true);
  static final sitting = WakeDog._upright();
  static final blinking = WakeDog._upright(blinks: true);

  final Uint32List dots;

  factory WakeDog._lying(int breath, {bool looks = false}) {
    final dog = WakeDog._(Uint32List(width * height))
      .._round(25, 22 - breath * .5, 13, 8.6 + breath * .5, fur)
      .._round(27, 25, 11.5, 6, _shade)
      .._round(24, 21 - breath * .5, 11, 7, fur)
      .._round(35, 26, 4, 3.2, fur, -.3)
      .._round(11, 24.5, 9.2, 6.8, fur)
      .._line()
      .._round(17, 23.5, 3.3, 6.2, _earShade, .5)
      .._round(16.6, 23, 2.6, 5.4, _ear, .5);
    for (var x = 0; x < width; x++) {
      final isOver = dog.dots[29 * width + x] != 0;
      for (var y = 30; y < height; y++) {
        dog._put(x, y, y == 30 && isOver ? outline : 0);
      }
    }
    if (looks) {
      dog
        .._all(const [
          (8, 23),
          (9, 23),
          (8, 24),
          (9, 24),
          (8, 25),
          (9, 25),
        ], _eye)
        .._put(8, 23, _gleam);
    } else {
      dog._all(const [(7, 24), (8, 25), (9, 25), (10, 24)], _eye);
    }
    return dog
      .._all(const [(2, 25), (3, 25), (2, 26)], _nose)
      .._all(const [(5, 27), (6, 27)], _cheek)
      .._all(const [(4, 28), (3, 28)], outline);
  }

  factory WakeDog._upright({bool blinks = false}) {
    final dog = WakeDog._(Uint32List(width * height))
      .._round(20, 24, 8.4, 8, fur)
      .._round(23, 26, 5.5, 6, _shade)
      .._round(18.5, 24, 6.6, 7, fur)
      .._round(20, 12.5, 11, 9.4, fur)
      .._line()
      .._round(8.4, 14.5, 3.6, 7.4, _earShade, .16)
      .._round(8.6, 13.8, 2.8, 6.6, _ear, .16)
      .._round(31.6, 14.5, 3.6, 7.4, _earShade, -.16)
      .._round(31.4, 13.8, 2.8, 6.6, _ear, -.16);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final color = dog.dots[y * width + x];
        if ((color == _ear || color == _earShade) && dog._isAtRim(x, y)) {
          dog._put(x, y, outline);
        }
      }
    }
    for (var x = 0; x < width; x++) {
      dog._put(x, 31, 0);
      if (dog.dots[29 * width + x] != 0) dog._put(x, 30, outline);
    }
    for (final (x, y, h) in const [(14, 26, 4), (20, 27, 3), (26, 26, 4)]) {
      for (var row = y; row < y + h; row++) {
        dog._put(x, row, outline);
      }
    }
    for (final x in const [14, 24]) {
      if (blinks) {
        dog._all([(x, 13), (x + 1, 13), (x + 2, 13)], _eye);
        continue;
      }
      for (var y = 11; y < 15; y++) {
        dog._all([(x, y), (x + 1, y), (x + 2, y)], _eye);
      }
      dog._all([(x, 11), (x + 1, 11)], _gleam);
    }
    return dog
      .._all(const [(19, 15), (20, 15), (21, 15), (20, 16)], _nose)
      .._all(const [(18, 18), (19, 18), (21, 18), (22, 18), (20, 17)], outline)
      .._all(const [
        (11, 16), (12, 16), (12, 17), (28, 16), (29, 16), (28, 17), //
      ], _cheek);
  }

  void _put(int x, int y, int color) => dots[y * width + x] = color;

  void _all(List<(int, int)> places, int color) {
    for (final (x, y) in places) {
      _put(x, y, color);
    }
  }

  void _round(
    double left,
    double top,
    double across,
    double down,
    int color, [
    double turn = 0,
  ]) {
    final (sin, cos) = (math.sin(turn), math.cos(turn));
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final (dx, dy) = (x + .5 - left, y + .5 - top);
        final a = (dx * cos + dy * sin) / across;
        final b = (dy * cos - dx * sin) / down;
        if (a * a + b * b <= 1) _put(x, y, color);
      }
    }
  }

  static const _beside = [(1, 0), (-1, 0), (0, 1), (0, -1)];

  bool _isAtRim(int x, int y) =>
      _beside.any((it) => dots[(y + it.$2) * width + x + it.$1] == 0);

  /// Draws its outline around what is there so far.
  void _line() {
    final before = Uint32List.fromList(dots);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (before[y * width + x] != 0) continue;
        final isBeside = _beside.any((it) {
          final (column, row) = (x + it.$1, y + it.$2);
          return column >= 0 &&
              row >= 0 &&
              column < width &&
              row < height &&
              before[row * width + column] != 0;
        });
        if (isBeside) _put(x, y, outline);
      }
    }
  }
}
