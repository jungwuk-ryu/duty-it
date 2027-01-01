import 'dart:math' as math;
import 'dart:typed_data';

/// Parts the pixels of a picture into those that are in and those that are
/// out, where that costs the least in all: each pixel leans to one side, and
/// neighbours have a price for being parted.
///
/// This is the way of Boykov and Kolmogorov, "An Experimental Comparison of
/// Min-Cut/Max-Flow Algorithms for Energy Minimization in Vision". Two trees
/// grow, from what is in and from what is out. Where they meet, as much as
/// there is room for flows through, and what that cuts off looks for a new
/// parent.
class GridCut {
  GridCut(this.width, this.height)
    : _stride = width + 2,
      _leaning = Int32List((width + 2) * (height + 2)),
      _room = Int32List((width + 2) * (height + 2) * ways.length);

  /// From a pixel to those around it. The way back from one is the one as far
  /// from the end of the list.
  static const ways = [
    (-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1), //
  ];

  static int _back(int way) => 7 - way;

  final int width;
  final int height;

  /// There is an empty line around the picture, so that nobody has to look
  /// where it ends.
  final int _stride;
  late final _offsets = [for (final (x, y) in ways) y * _stride + x];

  /// How much more a pixel wants to be in than out.
  final Int32List _leaning;

  /// What still fits through from each pixel each way.
  final Int32List _room;

  int _at(int x, int y) => (y + 1) * _stride + x + 1;

  void lean(int x, int y, int amount) => _leaning[_at(x, y)] = amount;

  /// Sets the price of parting a pixel from the one next to it on [way], which
  /// has to be there.
  void join(int x, int y, int way, int price) {
    final at = _at(x, y);
    _room[at * 8 + way] = price;
    _room[(at + _offsets[way]) * 8 + _back(way)] = price;
  }

  // Parents are a way, or one of these.
  static const _none = -1;
  static const _root = -2;
  static const _orphan = -3;

  late final _parents = Int8List(_leaning.length);

  /// 1 where a pixel is in the tree of what is out.
  late final _isOut = Uint8List(_leaning.length);

  /// When a pixel was last seen to hang on its root, and how far from it.
  late final _seen = Int32List(_leaning.length);
  late final _far = Int32List(_leaning.length);
  int _now = 0;

  late final _waiting = _Queue(_leaning.length);
  final _orphans = <int>[];

  /// 1 for each pixel that is in, line by line. Can be asked once.
  Uint8List solve() {
    for (var at = 0; at < _leaning.length; at++) {
      if (_leaning[at] == 0) {
        _parents[at] = _none;
        continue;
      }
      _parents[at] = _root;
      _isOut[at] = _leaning[at] < 0 ? 1 : 0;
      _far[at] = 1;
      _waiting.add(at);
    }
    for (var at = _waiting.next(); at >= 0; at = _waiting.next()) {
      while (_parents[at] != _none) {
        final way = _grow(at);
        _now++;
        if (way < 0) break;
        if (_isOut[at] == 0) {
          _flow(at, way);
        } else {
          _flow(at + _offsets[way], _back(way));
        }
        _adopt();
      }
    }
    final isIn = Uint8List(width * height);
    for (var y = 0, i = 0; y < height; y++) {
      for (var x = 0; x < width; x++, i++) {
        final at = _at(x, y);
        if (_parents[at] != _none && _isOut[at] == 0) isIn[i] = 1;
      }
    }
    return isIn;
  }

  /// Whether something can still flow between [at] and the one on [way], away
  /// from what is in and towards what is out.
  int _roomFrom(int at, int way) => _isOut[at] == 0
      ? _room[at * 8 + way]
      : _room[(at + _offsets[way]) * 8 + _back(way)];

  /// Takes the free pixels around [at] into its tree. Returns the way to the
  /// other tree where it meets that.
  int _grow(int at) {
    for (var way = 0; way < 8; way++) {
      if (_roomFrom(at, way) == 0) continue;
      final next = at + _offsets[way];
      if (_parents[next] == _none) {
        _isOut[next] = _isOut[at];
        _parents[next] = _back(way);
        _seen[next] = _seen[at];
        _far[next] = _far[at] + 1;
        _waiting.add(next);
      } else if (_isOut[next] != _isOut[at]) {
        return way;
      } else if (_seen[next] <= _seen[at] && _far[next] > _far[at]) {
        // Closer to the root this way.
        _parents[next] = _back(way);
        _seen[next] = _seen[at];
        _far[next] = _far[at] + 1;
      }
    }
    return -1;
  }

  /// Sends what fits from the root of what is in to that of what is out, by
  /// the step on [way] from [at].
  void _flow(int at, int way) {
    final other = at + _offsets[way];
    var most = _room[at * 8 + way];
    var i = at;
    for (var up = _parents[i]; up != _root; up = _parents[i]) {
      i += _offsets[up];
      most = math.min(most, _room[i * 8 + _back(up)]);
    }
    most = math.min(most, _leaning[i]);
    i = other;
    for (var up = _parents[i]; up != _root; up = _parents[i]) {
      most = math.min(most, _room[i * 8 + up]);
      i += _offsets[up];
    }
    most = math.min(most, -_leaning[i]);

    _room[at * 8 + way] -= most;
    _room[other * 8 + _back(way)] += most;
    i = at;
    for (var up = _parents[i]; up != _root;) {
      final parent = i + _offsets[up];
      _room[i * 8 + up] += most;
      if ((_room[parent * 8 + _back(up)] -= most) == 0) _cutOff(i);
      i = parent;
      up = _parents[i];
    }
    if ((_leaning[i] -= most) == 0) _cutOff(i);
    i = other;
    for (var up = _parents[i]; up != _root;) {
      final parent = i + _offsets[up];
      _room[parent * 8 + _back(up)] += most;
      if ((_room[i * 8 + up] -= most) == 0) _cutOff(i);
      i = parent;
      up = _parents[i];
    }
    if ((_leaning[i] += most) == 0) _cutOff(i);
  }

  void _cutOff(int at) {
    _parents[at] = _orphan;
    _orphans.add(at);
  }

  /// Finds a new parent for each pixel that was cut off, or lets it go.
  void _adopt() {
    // Grows as pixels are let go, whose children are cut off with them.
    for (var i = 0; i < _orphans.length; i++) {
      final at = _orphans[i];
      var nearest = -1;
      var least = _endless;
      for (var way = 0; way < 8; way++) {
        if (!_leadsTo(at, way)) continue;
        final distance = _toRoot(at + _offsets[way]);
        if (distance < least) (nearest, least) = (way, distance);
      }
      if (nearest >= 0) {
        _parents[at] = nearest;
        _seen[at] = _now;
        _far[at] = least + 1;
        continue;
      }
      _parents[at] = _none;
      for (var way = 0; way < 8; way++) {
        final next = at + _offsets[way];
        final up = _parents[next];
        if (up == _none || _isOut[next] != _isOut[at]) continue;
        if (_leadsTo(at, way)) _waiting.add(next);
        if (up == _back(way)) _cutOff(next);
      }
    }
    _orphans.clear();
  }

  static const _endless = 1 << 30;

  /// Whether the pixel on [way] is in the tree of [at] and could be its
  /// parent.
  bool _leadsTo(int at, int way) {
    final next = at + _offsets[way];
    if (_parents[next] == _none || _isOut[next] != _isOut[at]) return false;
    final room = _isOut[at] == 0
        ? _room[next * 8 + _back(way)]
        : _room[at * 8 + way];
    return room > 0;
  }

  /// How far [from] is from its root, or [_endless] where the way there is
  /// broken.
  int _toRoot(int from) {
    var distance = 0;
    var at = from;
    while (true) {
      if (_seen[at] == _now) {
        distance += _far[at];
        break;
      }
      final up = _parents[at];
      distance++;
      if (up == _root) {
        _seen[at] = _now;
        _far[at] = 1;
        break;
      }
      if (up == _orphan) return _endless;
      at += _offsets[up];
    }
    // The next to ask need not go all the way.
    final whole = distance;
    for (at = from; _seen[at] != _now; at += _offsets[_parents[at]]) {
      _seen[at] = _now;
      _far[at] = distance--;
    }
    return whole;
  }
}

/// Pixels waiting for their turn, each at most once.
class _Queue {
  _Queue(int size) : _items = Int32List(size + 1), _isIn = Uint8List(size);

  final Int32List _items;
  final Uint8List _isIn;
  int _first = 0;
  int _end = 0;

  void add(int item) {
    if (_isIn[item] == 1) return;
    _isIn[item] = 1;
    _items[_end] = item;
    _end = (_end + 1) % _items.length;
  }

  /// -1 when nobody waits.
  int next() {
    if (_first == _end) return -1;
    final item = _items[_first];
    _first = (_first + 1) % _items.length;
    _isIn[item] = 0;
    return item;
  }
}
