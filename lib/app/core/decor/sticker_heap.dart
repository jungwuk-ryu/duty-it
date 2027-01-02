import 'dart:math' as math;
import 'dart:ui';

/// A sticker as it is put in a bag: which one it is, and how large.
typedef LooseSticker = ({String id, Size size});

/// A sticker that lies in a heap, or is on its way through it.
class FallingSticker {
  FallingSticker._(this.id, this.size) {
    // It bumps into others as one circle, or as a row of them where it is
    // long. They are a little smaller than it is: in a bag, edges slide over
    // each other.
    final broad = math.min(size.width, size.height) / 2;
    final long = math.max(size.width, size.height) / 2;
    final isLong = long > broad * 1.2;
    _radius = isLong ? broad * .92 : math.sqrt(broad * long) * .92;
    final out = isLong ? long * .94 - _radius : 0.0;
    final isHigh = size.height > size.width;
    _circles = [
      for (final at in switch (out) {
        0 => const [0.0],
        _ when out > _radius => [-out, 0.0, out],
        _ => [-out, out],
      })
        isHigh ? Offset(0, at) : Offset(at, 0),
    ];
    _reach = _radius + out;
    final weight = size.width * size.height / 2500;
    _ease = 1 / weight;
    _turnEase =
        12 /
        (weight * (size.width * size.width + size.height * size.height)) *
        1.1;
  }

  final String id;
  final Size size;

  late final double _radius;
  late final double _reach;
  late final List<Offset> _circles;

  /// How easily it is moved, and turned.
  late final double _ease;
  late final double _turnEase;

  double _x = 0, _y = 0, _turn = 0;
  double _wasX = 0, _wasY = 0, _wasTurn = 0;
  double _vx = 0, _vy = 0, _spin = 0;

  /// Its middle, from the left and from the foot of the bag. Up is less.
  Offset get middle => Offset(_x, _y);
  double get turn => _turn;

  double get _speed =>
      math.max(math.sqrt(_vx * _vx + _vy * _vy), _spin.abs() * _reach);
}

class _Touch {
  _Touch(this.a, this.b, this.nx, this.ny, this.ax, this.ay, this.bx, this.by)
    : speed = _between(a, b, nx, ny, ax, ay, bx, by);

  final FallingSticker a;

  /// Null for a side of the bag.
  final FallingSticker? b;

  /// From the first to the other.
  final double nx, ny;

  /// Where they touch, from the middle of each.
  final double ax, ay, bx, by;

  /// How fast they came apart before; less than nothing where they met.
  final double speed;

  double get now => _between(a, b, nx, ny, ax, ay, bx, by);

  static double _between(
    FallingSticker a,
    FallingSticker? b,
    double nx,
    double ny,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final x = (b == null ? 0 : b._vx - b._spin * by) - (a._vx - a._spin * ay);
    final y = (b == null ? 0 : b._vy + b._spin * bx) - (a._vy + a._spin * ax);
    return x * nx + y * ny;
  }
}

/// Stickers loose in a bag. They fall, roll and come to rest on each other
/// the way the phone is held.
///
/// Each step is cut into smaller ones, in which whatever overlaps is pushed
/// apart and keeps the speed it got from that. This stays calm where many lie
/// on top of each other.
class StickerHeap {
  StickerHeap(this._size, {math.Random? random})
    : _random = random ?? math.Random(7);

  final math.Random _random;
  final stickers = <FallingSticker>[];
  Size _size;

  /// How they are pulled, in the pull of the earth: to the right, and down.
  Offset _pull = upright;
  static const upright = Offset(0, 1);

  /// How they were pulled when they came to rest.
  Offset _restPull = upright;

  /// From the sides of the bag. The corners of a sticker reach into it.
  static const margin = 8.0;

  /// A bag is a small place: were things to fall as fast as they do, nobody
  /// would see them roll.
  static const _fall = 2300.0;
  static const _frame = 1 / 60;
  static const _parts = 6;
  static const _part = _frame / _parts;

  /// How well they hold on to each other, and to the bag. Two that roll side by
  /// side turn against each other: any better, and a whole row would be stuck.
  static const _grip = .02;
  static const _gripOfBag = .12;

  /// They lie one or two deep, where little comes of a little tilt.
  static const _sideways = 1.6;
  static const _bounce = .22;
  static const _fastest = 2600.0;

  /// The phone lies flat: nothing slides on the film by itself.
  static const _least = .12;

  /// Held so much differently, they begin to move. It is more than a hand
  /// trembles, and keeps the phone from drawing them all the time.
  static const _wake = .11;

  int _calmFrames = 0;
  int _busyFrames = 0;
  bool _isResting = false;

  /// Whether nothing moves until something happens.
  bool get isResting => _isResting || stickers.isEmpty;

  void _rouse() {
    _isResting = false;
    _calmFrames = 0;
    _busyFrames = 0;
  }

  /// Has the phone [held] in another way.
  void pull(Offset held) {
    final pull = Offset(held.dx * _sideways, held.dy);
    final length = pull.distance;
    _pull = length > 2.2 ? pull / length * 2.2 : pull;
    if ((_pull - _restPull).distance > _wake) {
      if (_isResting && _pull.distance > _least) _rouse();
      // What goes on is worth waiting for.
      if (!_isResting) _busyFrames = 0;
    }
  }

  /// Gives the bag another size. What lies at its foot stays there.
  void resize(Size size) {
    if (size == _size) return;
    final isNarrower = size.width < _size.width;
    _size = size;
    if (isNarrower ||
        stickers.any((each) => each._y - each._reach < margin - size.height)) {
      _rouse();
    }
  }

  /// Has [wanted] in the bag: what is in it already stays where it is, and the
  /// rest comes in from above.
  void fill(List<LooseSticker> wanted) {
    final left = [...stickers];
    final next = <FallingSticker>[];
    final fresh = <FallingSticker>[];
    for (final (:id, :size) in wanted) {
      final at = left.indexWhere((each) => each.id == id && each.size == size);
      if (at >= 0) {
        next.add(left.removeAt(at));
      } else {
        final sticker = FallingSticker._(id, size);
        next.add(sticker);
        fresh.add(sticker);
      }
    }
    if (fresh.isEmpty && left.isEmpty) return;
    stickers
      ..clear()
      ..addAll(next);
    _pourIn(fresh);
    _rouse();
  }

  /// Side by side over the bag, as far up as it takes.
  void _pourIn(List<FallingSticker> fresh) {
    var x = margin;
    var y = -_size.height;
    var high = 0.0;
    for (final each in fresh) {
      final reach = each._reach + 1;
      if (x + 2 * reach > _size.width - margin) {
        x = margin;
        y -= high;
        high = 0;
      }
      each
        .._x = math.min(
          x + reach + _random.nextDouble() * 6,
          math.max(_size.width / 2, _size.width - margin - reach),
        )
        .._y = y - reach
        .._turn = (_random.nextDouble() - .5) * 2.4
        .._spin = (_random.nextDouble() - .5) * 5
        .._vx = (_random.nextDouble() - .5) * 120
        .._vy = 0;
      x += 2 * reach;
      high = math.max(high, 2 * reach);
    }
  }

  /// Lets everything come to rest at once.
  void settle() {
    for (var i = 0; i < 420 && !isResting; i++) {
      step();
    }
    _rest();
  }

  /// Flicks what lies around [at], from the left and from the foot. Returns
  /// whether anything was there.
  bool poke(Offset at) {
    const reach = 74.0;
    final up = _pull.distance > _least
        ? -_pull / _pull.distance
        : const Offset(0, -1);
    var isHit = false;
    for (final each in stickers) {
      final away = each.middle - at;
      final near = 1 - (away.distance - each._reach).clamp(0, reach) / reach;
      if (near <= 0) continue;
      isHit = true;
      final out = away.distance < 1 ? Offset.zero : away / away.distance;
      final push = (up * 620 + out * 240) * near;
      each
        .._vx += push.dx
        .._vy += push.dy
        .._spin += (_random.nextDouble() - .5) * 16 * near;
    }
    if (isHit) _rouse();
    return isHit;
  }

  /// A sixtieth of a second goes by.
  void step() {
    if (isResting) return;
    final isFlat = _pull.distance < _least;
    final slide = math.exp(-(isFlat ? 5 : .35) * _part);
    final roll = math.exp(-(isFlat ? 6 : 1.1) * _part);
    for (var i = 0; i < _parts; i++) {
      _move(isFlat ? Offset.zero : _pull * _fall, slide, roll);
    }
    final fastest = stickers.fold(
      0.0,
      (most, each) => math.max(most, each._speed),
    );
    _busyFrames++;
    _calmFrames = fastest < 10 ? _calmFrames + 1 : 0;
    // A heap may go on trembling where nobody sees it.
    if (_calmFrames >= 14 || (_busyFrames > 300 && fastest < 50)) _rest();
  }

  void _rest() {
    _isResting = true;
    _restPull = _pull;
    for (final each in stickers) {
      each
        .._vx = 0
        .._vy = 0
        .._spin = 0;
    }
  }

  final _touches = <_Touch>[];

  void _move(Offset pull, double slide, double roll) {
    for (final each in stickers) {
      each
        .._wasX = each._x
        .._wasY = each._y
        .._wasTurn = each._turn
        .._vx = (each._vx + pull.dx * _part) * slide
        .._vy = (each._vy + pull.dy * _part) * slide
        .._spin = each._spin * roll;
      final speed = math.sqrt(each._vx * each._vx + each._vy * each._vy);
      if (speed > _fastest) {
        each
          .._vx *= _fastest / speed
          .._vy *= _fastest / speed;
      }
      each
        .._x += each._vx * _part
        .._y += each._vy * _part
        .._turn += each._spin * _part;
    }
    _touches.clear();
    for (var i = 0; i < stickers.length; i++) {
      final a = stickers[i];
      for (var j = i + 1; j < stickers.length; j++) {
        final b = stickers[j];
        final dx = b._x - a._x;
        final dy = b._y - a._y;
        final reach = a._reach + b._reach;
        if (dx * dx + dy * dy < reach * reach) _pushApart(a, b);
      }
    }
    for (final each in stickers) {
      _keepIn(each);
    }
    for (final each in stickers) {
      each
        .._vx = (each._x - each._wasX) / _part
        .._vy = (each._y - each._wasY) / _part
        .._spin = (each._turn - each._wasTurn) / _part;
    }
    for (final touch in _touches) {
      _settleSpeed(touch);
    }
  }

  void _pushApart(FallingSticker a, FallingSticker b) {
    for (final ca in a._circles) {
      for (final cb in b._circles) {
        final (ax, ay) = _turned(ca, a._turn);
        final (bx, by) = _turned(cb, b._turn);
        final dx = b._x + bx - a._x - ax;
        final dy = b._y + by - a._y - ay;
        final reach = a._radius + b._radius;
        final apart = dx * dx + dy * dy;
        if (apart >= reach * reach) continue;
        final distance = math.sqrt(apart);
        final nx = distance < 1e-6 ? 0.0 : dx / distance;
        final ny = distance < 1e-6 ? -1.0 : dy / distance;
        _push(
          a,
          b,
          nx,
          ny,
          ax + nx * a._radius,
          ay + ny * a._radius,
          bx - nx * b._radius,
          by - ny * b._radius,
          reach - distance,
        );
      }
    }
  }

  void _keepIn(FallingSticker each) {
    for (final circle in each._circles) {
      void side(double nx, double ny, double Function(double, double) deep) {
        final (x, y) = _turned(circle, each._turn);
        final over = deep(each._x + x, each._y + y) + each._radius;
        if (over <= 0) return;
        _push(
          each,
          null,
          nx,
          ny,
          x + nx * each._radius,
          y + ny * each._radius,
          0,
          0,
          over,
        );
      }

      side(0, 1, (_, y) => y + margin);
      side(-1, 0, (x, _) => margin - x);
      side(1, 0, (x, _) => x - _size.width + margin);
      // What still falls in comes through the top.
      if (each._vy <= 0 || each._y > -_size.height) {
        side(0, -1, (_, y) => margin - _size.height - y);
      }
    }
  }

  static (double, double) _turned(Offset at, double turn) {
    if (at == Offset.zero) return const (0, 0);
    final c = math.cos(turn);
    final s = math.sin(turn);
    return (at.dx * c - at.dy * s, at.dx * s + at.dy * c);
  }

  /// Pushes two apart that are [over] too close, and has them hold on to each
  /// other as well as they can.
  void _push(
    FallingSticker a,
    FallingSticker? b,
    double nx,
    double ny,
    double ax,
    double ay,
    double bx,
    double by,
    double over,
  ) {
    _touches.add(_Touch(a, b, nx, ny, ax, ay, bx, by));
    final push = over / _easeOf(a, b, nx, ny, ax, ay, bx, by);
    _shift(a, b, nx * push, ny * push, ax, ay, bx, by);

    // How far they slid along each other since the step began.
    final da = a._turn - a._wasTurn;
    final db = b == null ? 0.0 : b._turn - b._wasTurn;
    final sx =
        (b == null ? 0 : b._x - b._wasX - db * by) - (a._x - a._wasX - da * ay);
    final sy =
        (b == null ? 0 : b._y - b._wasY + db * bx) - (a._y - a._wasY + da * ax);
    final along = -sx * ny + sy * nx;
    if (along == 0) return;
    final (tx, ty) = (-ny, nx);
    final most = push * (b == null ? _gripOfBag : _grip);
    final held = (-along / _easeOf(a, b, tx, ty, ax, ay, bx, by)).clamp(
      -most,
      most,
    );
    _shift(a, b, tx * held, ty * held, ax, ay, bx, by);
  }

  static double _easeOf(
    FallingSticker a,
    FallingSticker? b,
    double nx,
    double ny,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    final ta = ax * ny - ay * nx;
    final tb = bx * ny - by * nx;
    return a._ease +
        a._turnEase * ta * ta +
        (b == null ? 0 : b._ease + b._turnEase * tb * tb);
  }

  static void _shift(
    FallingSticker a,
    FallingSticker? b,
    double px,
    double py,
    double ax,
    double ay,
    double bx,
    double by,
  ) {
    a
      .._x -= px * a._ease
      .._y -= py * a._ease
      .._turn -= (ax * py - ay * px) * a._turnEase;
    b
      ?.._x += px * b._ease
      .._y += py * b._ease
      .._turn += (bx * py - by * px) * b._turnEase;
  }

  /// They go apart as fast as they bounce, not as fast as they were pushed.
  static void _settleSpeed(_Touch touch) {
    final wanted = touch.speed < -60 ? -touch.speed * _bounce : 0.0;
    final more = wanted - touch.now;
    final _Touch(:a, :b, :nx, :ny, :ax, :ay, :bx, :by) = touch;
    final push = more / _easeOf(a, b, nx, ny, ax, ay, bx, by);
    final (px, py) = (nx * push, ny * push);
    a
      .._vx -= px * a._ease
      .._vy -= py * a._ease
      .._spin -= (ax * py - ay * px) * a._turnEase;
    b
      ?.._vx += px * b._ease
      .._vy += py * b._ease
      .._spin += (bx * py - by * px) * b._turnEase;
  }
}
