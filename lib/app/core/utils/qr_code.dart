import 'dart:convert';

import 'package:flutter/foundation.dart';

/// A QR code of a short text, such as an address. It can lose about a seventh
/// of itself to glare and fingers (level M) and holds up to 106 bytes.
@immutable
class QrCode {
  const QrCode._(this.size, this._modules);

  factory QrCode.of(String text) {
    final bytes = utf8.encode(text);
    final version = _versions.indexWhere(
      (version) => bytes.length <= version.data - 2,
    );
    if (version < 0) {
      throw ArgumentError.value(text, 'text', 'does not fit a QR code');
    }
    return _Drawing(version + 1).draw(_codewords(bytes, _versions[version]));
  }

  /// So many modules a side.
  final int size;
  final Uint8List _modules;

  bool isDark(int x, int y) => _modules[y * size + x] == 1;

  /// How much room for data and for correction each size has, and over how
  /// many blocks it is spread. All blocks of one size are equally long.
  static const _versions = [
    (data: 16, correction: 10, blocks: 1),
    (data: 28, correction: 16, blocks: 1),
    (data: 44, correction: 26, blocks: 1),
    (data: 64, correction: 18, blocks: 2),
    (data: 86, correction: 24, blocks: 2),
    (data: 108, correction: 16, blocks: 4),
  ];

  /// What is drawn: the text and what puts it right, block by block in turn.
  static List<int> _codewords(
    List<int> bytes,
    ({int data, int correction, int blocks}) version,
  ) {
    // The kind of text (0100) and its length, then the text itself, are all
    // half a byte off. Another four empty bits end it.
    final data = Uint8List(version.data);
    data[0] = 0x40 | bytes.length >> 4;
    var last = bytes.length << 4 & 0xF0;
    for (final (index, byte) in bytes.indexed) {
      data[index + 1] = last | byte >> 4;
      last = byte << 4 & 0xF0;
    }
    data[bytes.length + 1] = last;
    for (var i = bytes.length + 2; i < data.length; i++) {
      data[i] = (i - bytes.length).isEven ? 0xEC : 0x11;
    }

    final length = version.data ~/ version.blocks;
    final blocks = [
      for (var i = 0; i < version.blocks; i++)
        Uint8List.sublistView(data, i * length, (i + 1) * length),
    ];
    final corrections = [
      for (final block in blocks) _correctionOf(block, version.correction),
    ];
    return [
      for (var i = 0; i < length; i++)
        for (final block in blocks) block[i],
      for (var i = 0; i < version.correction; i++)
        for (final correction in corrections) correction[i],
    ];
  }

  /// Multiplies in the field of 256 elements QR codes reckon in.
  static int _times(int a, int b) {
    var product = 0;
    for (var bit = 7; bit >= 0; bit--) {
      product = (product << 1) ^ ((product >> 7) * 0x11D);
      product ^= (b >> bit & 1) * a;
    }
    return product;
  }

  /// The Reed–Solomon remainder of [block].
  static Uint8List _correctionOf(Uint8List block, int length) {
    final divisor = Uint8List(length)..[length - 1] = 1;
    var root = 1;
    for (var i = 0; i < length; i++) {
      for (var j = 0; j < length; j++) {
        divisor[j] = _times(divisor[j], root);
        if (j + 1 < length) divisor[j] ^= divisor[j + 1];
      }
      root = _times(root, 2);
    }
    final rest = Uint8List(length);
    for (final byte in block) {
      final factor = byte ^ rest[0];
      rest.setRange(0, length - 1, rest, 1);
      rest[length - 1] = 0;
      for (var i = 0; i < length; i++) {
        rest[i] ^= _times(divisor[i], factor);
      }
    }
    return rest;
  }
}

class _Drawing {
  _Drawing(int version) : size = 17 + version * 4 {
    for (var i = 0; i < size; i++) {
      _fix(6, i, i.isEven);
      _fix(i, 6, i.isEven);
    }
    _drawCorner(3, 3);
    _drawCorner(size - 4, 3);
    _drawCorner(3, size - 4);
    if (version > 1) _drawAnchor(size - 7);
    // Keeps the places of the format before the data takes them.
    _drawFormat(0);
  }

  final int size;
  late final _modules = Uint8List(size * size);

  /// Modules that say how to read the rest, which no mask turns over.
  late final _fixed = Uint8List(size * size);

  void _fix(int x, int y, bool isDark) {
    _modules[y * size + x] = isDark ? 1 : 0;
    _fixed[y * size + x] = 1;
  }

  /// One of the three big squares, with the light around it.
  void _drawCorner(int centerX, int centerY) {
    for (var dy = -4; dy <= 4; dy++) {
      for (var dx = -4; dx <= 4; dx++) {
        final (x, y) = (centerX + dx, centerY + dy);
        if (x < 0 || y < 0 || x >= size || y >= size) continue;
        final distance = _far(dx, dy);
        _fix(x, y, distance != 2 && distance != 4);
      }
    }
  }

  void _drawAnchor(int center) {
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        _fix(center + dx, center + dy, _far(dx, dy) != 1);
      }
    }
  }

  static int _far(int dx, int dy) => dx.abs() > dy.abs() ? dx.abs() : dy.abs();

  /// The level of correction, M (00), and the [mask], twice.
  void _drawFormat(int mask) {
    var rest = mask;
    for (var i = 0; i < 10; i++) {
      rest = (rest << 1) ^ ((rest >> 9) * 0x537);
    }
    final bits = (mask << 10 | rest) ^ 0x5412;
    bool bit(int i) => bits >> i & 1 == 1;

    for (var i = 0; i <= 5; i++) {
      _fix(8, i, bit(i));
    }
    _fix(8, 7, bit(6));
    _fix(8, 8, bit(7));
    _fix(7, 8, bit(8));
    for (var i = 9; i < 15; i++) {
      _fix(14 - i, 8, bit(i));
    }
    for (var i = 0; i < 8; i++) {
      _fix(size - 1 - i, 8, bit(i));
    }
    for (var i = 8; i < 15; i++) {
      _fix(8, size - 15 + i, bit(i));
    }
    _fix(8, size - 8, true);
  }

  /// Up and down in columns two wide, from the right.
  void _drawData(List<int> codewords) {
    var next = 0;
    for (var right = size - 1; right >= 1; right -= 2) {
      if (right == 6) right = 5;
      final isUpward = (right + 1) & 2 == 0;
      for (var step = 0; step < size; step++) {
        final y = isUpward ? size - 1 - step : step;
        for (final x in [right, right - 1]) {
          if (_fixed[y * size + x] == 1) continue;
          if (next < codewords.length * 8) {
            _modules[y * size + x] =
                codewords[next >> 3] >> (7 - (next & 7)) & 1;
            next++;
          }
        }
      }
    }
  }

  void _mask(int mask) {
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        if (_fixed[y * size + x] == 1) continue;
        final isTurned = switch (mask) {
          0 => (x + y) % 2 == 0,
          1 => y % 2 == 0,
          2 => x % 3 == 0,
          3 => (x + y) % 3 == 0,
          4 => (x ~/ 3 + y ~/ 2) % 2 == 0,
          5 => x * y % 2 + x * y % 3 == 0,
          6 => (x * y % 2 + x * y % 3) % 2 == 0,
          _ => ((x + y) % 2 + x * y % 3) % 2 == 0,
        };
        if (isTurned) _modules[y * size + x] ^= 1;
      }
    }
  }

  /// Draws [codewords] under the mask that is the easiest to read.
  QrCode draw(List<int> codewords) {
    _drawData(codewords);
    var best = 0;
    var least = -1;
    for (var mask = 0; mask < 8; mask++) {
      _mask(mask);
      _drawFormat(mask);
      final trouble = _trouble();
      if (least < 0 || trouble < least) (best, least) = (mask, trouble);
      // The same again takes it back.
      _mask(mask);
    }
    _mask(best);
    _drawFormat(best);
    return QrCode._(size, _modules);
  }

  /// How much there is to mislead a reader: long runs, blocks, what looks like
  /// one of the corners, and too much of either shade.
  int _trouble() {
    var trouble = 0;
    var dark = 0;
    for (var line = 0; line < size; line++) {
      for (final isRow in [true, false]) {
        int at(int i) => _modules[isRow ? line * size + i : i * size + line];
        var run = 0;
        var window = 0;
        for (var i = 0; i < size; i++) {
          run = i > 0 && at(i) == at(i - 1) ? run + 1 : 1;
          if (run == 5) trouble += 3;
          if (run > 5) trouble++;
          window = (window << 1 | at(i)) & 0x7FF;
          if (i >= 10 && (window == 0x05D || window == 0x5D0)) trouble += 40;
          if (isRow) dark += at(i);
        }
      }
    }
    for (var y = 0; y + 1 < size; y++) {
      for (var x = 0; x + 1 < size; x++) {
        final i = y * size + x;
        final shades =
            _modules[i] +
            _modules[i + 1] +
            _modules[i + size] +
            _modules[i + size + 1];
        if (shades % 4 == 0) trouble += 3;
      }
    }
    final total = size * size;
    return trouble + ((dark * 20 - total * 10).abs() ~/ total) * 10;
  }
}
