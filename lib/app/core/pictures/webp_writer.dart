import 'dart:math' as math;
import 'dart:typed_data';

import 'package:duty_it/app/core/pictures/pixels.dart';

/// Writes pictures as WebP files without losing anything of them. Phones read
/// these files, but only some can write them.
///
/// The format is laid down in RFC 9649. Of its ways to make a file small this
/// takes those that pay for pictures of a few hundred pixels: each pixel is
/// told from the ones around it, and what repeats is told once.
abstract final class WebpWriter {
  /// The most the format has room for.
  static const mostSide = 1 << 14;

  static Uint8List write(Pixels picture) {
    final Pixels(:bytes, :width, :height) = picture;
    assert(width > 0 && width <= mostSide && height > 0 && height <= mostSide);
    final colors = Uint32List(width * height);
    var isSolid = true;
    for (var i = 0, at = 0; i < colors.length; i++, at += 4) {
      final alpha = bytes[at + 3];
      if (alpha != 255) isSolid = false;
      // Whatever colour is behind nothing at all only takes room.
      if (alpha == 0) continue;
      final green = bytes[at + 1];
      // Red and blue mostly go along with green.
      colors[i] =
          alpha << 24 |
          (bytes[at] - green & 255) << 16 |
          green << 8 |
          bytes[at + 2] - green & 255;
    }

    // A photo is told best from its neighbours, a drawing of a few colours by
    // those colours.
    final told = _Bits();
    final plain = _Bits();
    for (final bits in [told, plain]) {
      bits
        ..add(_signature, 8)
        ..add(width - 1, 14)
        ..add(height - 1, 14)
        ..add(isSolid ? 0 : 1, 1)
        ..add(0, 3)
        ..add(1, 1)
        ..add(_subtractGreen, 2);
    }
    final (:modes, :rest, :columns) = _tell(colors, width, height);
    told
      ..add(1, 1)
      ..add(_predict, 2)
      ..add(_blockBits - 2, 3);
    _image(told, modes, columns);
    told.add(0, 1);
    _image(told, rest, width, isMain: true);
    plain.add(0, 1);
    _image(plain, colors, width, isMain: true);

    final a = told.finish();
    final b = plain.finish();
    return _file(a.length <= b.length ? a : b);
  }

  static const _signature = 0x2F;
  static const _predict = 0;
  static const _subtractGreen = 2;

  /// The pixels of a block, 16 by 16, are all told in the same way.
  static const _blockBits = 4;

  static Uint8List _file(Uint8List data) {
    final padded = data.length + (data.length & 1);
    final file = Uint8List(20 + padded);
    void word(int at, String text) => file.setAll(at, text.codeUnits);
    final sizes = ByteData.sublistView(file);
    word(0, 'RIFF');
    sizes.setUint32(4, 12 + padded, Endian.little);
    word(8, 'WEBP');
    word(12, 'VP8L');
    sizes.setUint32(16, data.length, Endian.little);
    file.setAll(20, data);
    return file;
  }

  // ---------- Each pixel from those before it ----------

  /// What is left of each pixel once it was guessed from those to the left and
  /// above, and in which way each block guesses.
  static ({Uint32List modes, Uint32List rest, int columns}) _tell(
    Uint32List colors,
    int width,
    int height,
  ) {
    const side = 1 << _blockBits;
    final columns = (width + side - 1) >> _blockBits;
    final rows = (height + side - 1) >> _blockBits;
    final modes = Uint32List(columns * rows);
    final rest = Uint32List(colors.length);
    final costs = Int32List(_modes);
    for (var row = 0; row < rows; row++) {
      final top = row << _blockBits;
      final bottom = math.min(height, top + side);
      for (var column = 0; column < columns; column++) {
        final left = column << _blockBits;
        final right = math.min(width, left + side);
        // The first row and column have a way of their own.
        costs.fillRange(0, _modes, 0);
        for (var y = math.max(1, top); y < bottom; y++) {
          for (var x = math.max(1, left); x < right; x++) {
            final at = y * width + x;
            final color = colors[at];
            for (var mode = 1; mode < _modes; mode++) {
              costs[mode] += _cost(color, _guess(mode, colors, at, width));
            }
          }
        }
        var best = 1;
        for (var mode = 2; mode < _modes; mode++) {
          if (costs[mode] < costs[best]) best = mode;
        }
        modes[row * columns + column] = 0xFF000000 | best << 8;
        for (var y = top; y < bottom; y++) {
          for (var x = left; x < right; x++) {
            final at = y * width + x;
            final guess = switch ((x, y)) {
              (0, 0) => 0xFF000000,
              (_, 0) => colors[at - 1],
              (0, _) => colors[at - width],
              _ => _guess(best, colors, at, width),
            };
            rest[at] = _less(colors[at], guess);
          }
        }
      }
    }
    return (modes: modes, rest: rest, columns: columns);
  }

  static const _modes = 14;

  /// How far the parts of [color] are from those of [guess].
  static int _cost(int color, int guess) {
    var sum = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final off = (color >> shift & 255) - (guess >> shift & 255) & 255;
      sum += off < 128 ? off : 256 - off;
    }
    return sum;
  }

  /// Each part of [color] less that of [guess], beginning anew below nothing.
  static int _less(int color, int guess) {
    // Two parts at a time, a whole round between them so that none runs short.
    const round = 0x01000100;
    final alphaAndGreen =
        round + (color >> 8 & 0xFF00FF) - (guess >> 8 & 0xFF00FF);
    final redAndBlue = round + (color & 0xFF00FF) - (guess & 0xFF00FF);
    return (alphaAndGreen & 0xFF00FF) << 8 | redAndBlue & 0xFF00FF;
  }

  static int _guess(int mode, Uint32List colors, int at, int width) {
    final left = colors[at - 1];
    // Beyond the right edge follows the first pixel of the row itself.
    final above = colors[at - width];
    return switch (mode) {
      1 => left,
      2 => above,
      3 => colors[at - width + 1],
      4 => colors[at - width - 1],
      5 => _mean(_mean(left, colors[at - width + 1]), above),
      6 => _mean(left, colors[at - width - 1]),
      7 => _mean(left, above),
      8 => _mean(colors[at - width - 1], above),
      9 => _mean(above, colors[at - width + 1]),
      10 => _mean(
        _mean(left, colors[at - width - 1]),
        _mean(above, colors[at - width + 1]),
      ),
      11 => _nearer(left, above, colors[at - width - 1]),
      12 => _slope(left, above, colors[at - width - 1]),
      _ => _halfSlope(_mean(left, above), colors[at - width - 1]),
    };
  }

  static int _mean(int a, int b) => ((a ^ b) >> 1 & 0x7F7F7F7F) + (a & b);

  /// Of [left] and [above], the one that is nearer to where a plane through
  /// the three would be.
  static int _nearer(int left, int above, int corner) {
    var toLeft = 0;
    var toAbove = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final l = left >> shift & 255;
      final t = above >> shift & 255;
      final c = corner >> shift & 255;
      toLeft += (t - c).abs();
      toAbove += (l - c).abs();
    }
    return toLeft < toAbove ? left : above;
  }

  static int _slope(int left, int above, int corner) {
    var color = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final part =
          (left >> shift & 255) +
          (above >> shift & 255) -
          (corner >> shift & 255);
      color |= part.clamp(0, 255) << shift;
    }
    return color;
  }

  static int _halfSlope(int mean, int corner) {
    var color = 0;
    for (var shift = 0; shift < 32; shift += 8) {
      final part = mean >> shift & 255;
      final step = (part - (corner >> shift & 255)) ~/ 2;
      color |= (part + step).clamp(0, 255) << shift;
    }
    return color;
  }

  // ---------- As few bits as it takes ----------

  static const _lengths = 24;
  static const _distances = 40;

  /// Fewer pixels are told as fast one by one.
  static const _leastCopy = 3;
  static const _mostCopy = 4096;

  /// Writes the pixels, those that repeat the ones before them or above them
  /// as a copy.
  static void _image(
    _Bits bits,
    Uint32List colors,
    int width, {
    bool isMain = false,
  }) {
    // Pairs: a colour and -1, or how many to copy and from how far.
    final tokens = Int64List(colors.length * 2);
    var count = 0;
    int run(int at, int back) {
      if (at < back) return 0;
      var end = at;
      final most = math.min(colors.length, at + _mostCopy);
      while (end < most && colors[end] == colors[end - back]) {
        end++;
      }
      return end - at;
    }

    final green = List.filled(256 + _lengths, 0);
    final red = List.filled(256, 0);
    final blue = List.filled(256, 0);
    final alpha = List.filled(256, 0);
    final distance = List.filled(_distances, 0);
    for (var at = 0; at < colors.length; count += 2) {
      final along = run(at, 1);
      final above = run(at, width);
      final copy = math.max(along, above);
      if (copy < _leastCopy) {
        final color = colors[at++];
        tokens[count] = color;
        tokens[count + 1] = -1;
        green[color >> 8 & 255]++;
        red[color >> 16 & 255]++;
        blue[color & 255]++;
        alpha[color >> 24]++;
      } else {
        // The two nearest have the shortest names of all.
        final from = above > along ? _above : _before;
        tokens[count] = copy;
        tokens[count + 1] = from;
        green[256 + _parts(copy).symbol]++;
        distance[_parts(from).symbol]++;
        at += copy;
      }
    }

    // No colours to remember, and one set of codes for all of it.
    bits.add(0, 1);
    if (isMain) bits.add(0, 1);
    final codes = [
      for (final counts in [green, red, blue, alpha, distance])
        _Code(counts, most: 15),
    ];
    for (final code in codes) {
      code.tell(bits);
    }
    for (var i = 0; i < count; i += 2) {
      final value = tokens[i];
      if (tokens[i + 1] < 0) {
        codes[0].write(bits, value >> 8 & 255);
        codes[1].write(bits, value >> 16 & 255);
        codes[2].write(bits, value & 255);
        codes[3].write(bits, value >> 24);
      } else {
        final length = _parts(value);
        codes[0].write(bits, 256 + length.symbol);
        bits.add(length.rest, length.bits);
        final from = _parts(tokens[i + 1]);
        codes[4].write(bits, from.symbol);
        bits.add(from.rest, from.bits);
      }
    }
  }

  static const _above = 1;
  static const _before = 2;

  /// Large numbers are a symbol for about how large, and bits for the rest.
  static ({int symbol, int bits, int rest}) _parts(int value) {
    if (value <= 4) return (symbol: value - 1, bits: 0, rest: 0);
    final from = value - 1;
    final high = from.bitLength - 1;
    final bits = high - 1;
    return (
      symbol: 2 * high + (from >> bits & 1),
      bits: bits,
      rest: from & (1 << bits) - 1,
    );
  }
}

/// Bits put one after the other, the low ones first.
class _Bits {
  final _bytes = BytesBuilder(copy: false);
  int _held = 0;
  int _count = 0;

  void add(int value, int bits) {
    _held |= value << _count;
    _count += bits;
    while (_count >= 8) {
      _bytes.addByte(_held & 255);
      _held >>= 8;
      _count -= 8;
    }
  }

  Uint8List finish() {
    if (_count > 0) add(0, 8 - _count);
    return _bytes.takeBytes();
  }
}

/// A Huffman code: the more often a symbol comes, the shorter it is.
class _Code {
  _Code(this._counts, {required int most})
    : _sizes = Uint8List(_counts.length),
      _names = Uint32List(_counts.length) {
    _used = [
      for (var i = 0; i < _counts.length; i++)
        if (_counts[i] > 0) i,
    ];
    if (_used.length > 1) {
      _measure(most);
    } else if (_used.length == 1) {
      _sizes[_used.single] = 1;
    }
    _name(most);
  }

  final List<int> _counts;
  final Uint8List _sizes;
  final Uint32List _names;
  late final List<int> _used;

  /// Finds how long each symbol gets to be, none longer than [most].
  void _measure(int most) {
    // Rare symbols count for more until the tree is flat enough.
    for (var least = 1; ; least *= 2) {
      final leaves =
          [
            for (final symbol in _used)
              (count: math.max(_counts[symbol], least), symbol: symbol),
          ]..sort((a, b) {
            final byCount = a.count.compareTo(b.count);
            return byCount != 0 ? byCount : a.symbol.compareTo(b.symbol);
          });
      final n = leaves.length;
      final counts = [for (final leaf in leaves) leaf.count];
      final parents = List.filled(2 * n - 1, 0);
      // Leaves and joints both come in order, the smallest of either first.
      var leaf = 0;
      var joint = n;
      int smallest() =>
          leaf < n && (joint >= counts.length || counts[leaf] <= counts[joint])
          ? leaf++
          : joint++;
      while (counts.length < 2 * n - 1) {
        final a = smallest();
        final b = smallest();
        parents[a] = parents[b] = counts.length;
        counts.add(counts[a] + counts[b]);
      }
      final depths = List.filled(2 * n - 1, 0);
      var deepest = 0;
      for (var i = 2 * n - 3; i >= 0; i--) {
        depths[i] = depths[parents[i]] + 1;
        if (i < n) deepest = math.max(deepest, depths[i]);
      }
      if (deepest > most) continue;
      for (var i = 0; i < n; i++) {
        _sizes[leaves[i].symbol] = depths[i];
      }
      return;
    }
  }

  void _name(int most) {
    final next = List.filled(most + 2, 0);
    for (final size in _sizes) {
      if (size > 0) next[size + 1]++;
    }
    for (var size = 1; size <= most; size++) {
      next[size + 1] = next[size + 1] + next[size] << 1;
    }
    for (var symbol = 0; symbol < _sizes.length; symbol++) {
      final size = _sizes[symbol];
      if (size == 0) continue;
      var name = next[size]++;
      // Read from the other end.
      for (var i = 0; i < size; i++) {
        _names[symbol] = _names[symbol] << 1 | name & 1;
        name >>= 1;
      }
    }
  }

  void write(_Bits bits, int symbol) {
    // Where there is only one there is nothing to tell.
    if (_used.length > 1) bits.add(_names[symbol], _sizes[symbol]);
  }

  static const _tokenOrder = [
    17, 18, 0, 1, 2, 3, 4, 5, 16, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, //
  ];

  /// Writes the code itself, for the reader to know it.
  void tell(_Bits bits) {
    if (_used.length <= 2 && _used.every((symbol) => symbol < 256)) {
      final [first, ...others] = _used.isEmpty ? [0] : _used;
      bits
        ..add(1, 1)
        ..add(others.length, 1);
      if (first < 2) {
        bits
          ..add(0, 1)
          ..add(first, 1);
      } else {
        bits
          ..add(1, 1)
          ..add(first, 8);
      }
      for (final symbol in others) {
        bits.add(symbol, 8);
      }
      return;
    }
    final tokens = _tokens();
    final counts = List.filled(_tokenOrder.length, 0);
    for (final (token, _, _) in tokens) {
      counts[token]++;
    }
    final code = _Code(counts, most: 7);
    var told = _tokenOrder.length;
    while (told > 4 && code._sizes[_tokenOrder[told - 1]] == 0) {
      told--;
    }
    bits
      ..add(0, 1)
      ..add(told - 4, 4);
    for (final token in _tokenOrder.take(told)) {
      bits.add(code._sizes[token], 3);
    }
    // The sizes of all symbols follow.
    bits.add(0, 1);
    for (final (token, extra, extraBits) in tokens) {
      code.write(bits, token);
      bits.add(extra, extraBits);
    }
  }

  /// The sizes one after the other, those that repeat told once.
  List<(int token, int extra, int extraBits)> _tokens() {
    final tokens = <(int, int, int)>[];
    var last = 8;
    for (var at = 0; at < _sizes.length;) {
      final size = _sizes[at];
      var end = at + 1;
      while (end < _sizes.length && _sizes[end] == size) {
        end++;
      }
      var left = end - at;
      at = end;
      if (size == 0) {
        while (left >= 11) {
          final zeros = math.min(left, 138);
          tokens.add((18, zeros - 11, 7));
          left -= zeros;
        }
        if (left >= 3) {
          tokens.add((17, left - 3, 3));
          left = 0;
        }
      } else {
        if (size != last) {
          tokens.add((size, 0, 0));
          left--;
          last = size;
        }
        while (left >= 3) {
          final same = math.min(left, 6);
          tokens.add((16, same - 3, 2));
          left -= same;
        }
      }
      for (; left > 0; left--) {
        tokens.add((size, 0, 0));
      }
    }
    return tokens;
  }
}
