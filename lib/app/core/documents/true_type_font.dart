import 'dart:math' as math;
import 'dart:typed_data';

/// A font as it lies in its file, as far as it takes to set text with it:
/// which shape stands for a letter, how wide that is, and a smaller file with
/// nothing in it but the shapes that were used.
class TrueTypeFont {
  /// Throws a [FormatException] for a font of another kind.
  factory TrueTypeFont(Uint8List file) {
    final data = ByteData.sublistView(file);
    if (data.getUint32(0) != _version) {
      throw const FormatException('Not a TrueType font');
    }
    final tables = <String, ByteData>{};
    for (var i = 0; i < data.getUint16(4); i++) {
      final at = 12 + 16 * i;
      final start = data.getUint32(at + 8);
      tables[String.fromCharCodes(file, at, at + 4)] = ByteData.sublistView(
        file,
        start,
        start + data.getUint32(at + 12),
      );
    }
    return TrueTypeFont._(tables, _lettersIn(tables['cmap']!));
  }

  TrueTypeFont._(this._tables, this._letters);

  static const _version = 0x00010000;

  /// The list of letters that knows all of Unicode.
  static ByteData _lettersIn(ByteData lists) {
    for (var i = 0; i < lists.getUint16(2); i++) {
      final at = lists.getUint32(8 + 8 * i);
      if (lists.getUint16(at) == 12) return ByteData.sublistView(lists, at);
    }
    throw const FormatException('No list of letters');
  }

  final Map<String, ByteData> _tables;
  final ByteData _letters;

  ByteData get _head => _tables['head']!;
  ByteData get _hhea => _tables['hhea']!;

  /// All other measures are in parts of the height of a line of type, this
  /// many of them.
  late final int unitsPerEm = _head.getUint16(18);
  late final int ascent = _hhea.getInt16(4);

  /// Below the line, so that it is negative.
  late final int descent = _hhea.getInt16(6);
  late final int capHeight = _tables['OS/2']!.getInt16(88);

  /// Left, bottom, right and top of what the largest shapes take.
  late final List<int> box = [
    for (var i = 0; i < 4; i++) _head.getInt16(36 + 2 * i),
  ];

  late final int _shapeCount = _tables['maxp']!.getUint16(4);
  late final int _widthCount = _hhea.getUint16(34);

  /// The number of the shape for a letter, or null where the font has none.
  int? shapeOf(int letter) {
    var low = 0;
    var high = _letters.getUint32(12) - 1;
    while (low <= high) {
      final middle = (low + high) >> 1;
      final at = 16 + 12 * middle;
      final first = _letters.getUint32(at);
      if (letter < first) {
        high = middle - 1;
      } else if (letter > _letters.getUint32(at + 4)) {
        low = middle + 1;
      } else {
        return _letters.getUint32(at + 8) + letter - first;
      }
    }
    return null;
  }

  int widthOf(int shape) =>
      _tables['hmtx']!.getUint16(4 * math.min(shape, _widthCount - 1));

  int _placeOf(int shape) {
    final places = _tables['loca']!;
    return _head.getInt16(50) == 0
        ? 2 * places.getUint16(2 * shape)
        : places.getUint32(4 * shape);
  }

  Uint8List _outlineOf(int shape) => Uint8List.sublistView(
    _tables['glyf']!,
    _placeOf(shape),
    _placeOf(shape + 1),
  );

  /// Other shapes that one is put together from.
  static Iterable<int> _partsOf(Uint8List outline) sync* {
    if (outline.isEmpty) return;
    final data = ByteData.sublistView(outline);
    // Only of those with parts the number of lines is negative.
    if (data.getInt16(0) >= 0) return;
    var at = 10;
    while (true) {
      final flags = data.getUint16(at);
      yield data.getUint16(at + 2);
      if (flags & 0x20 == 0) return;
      at += 4;
      at += flags & 0x01 != 0 ? 4 : 2;
      if (flags & 0x08 != 0) at += 2;
      if (flags & 0x40 != 0) at += 4;
      if (flags & 0x80 != 0) at += 8;
    }
  }

  /// A font with only [shapes] in it, each under the number that it has here.
  Uint8List only(Iterable<int> shapes) {
    final kept = <int>{};
    // The first stands for whatever is missing. A font cannot be without it.
    final waiting = [0, ...shapes];
    while (waiting.isNotEmpty) {
      final shape = waiting.removeLast();
      if (kept.add(shape)) waiting.addAll(_partsOf(_outlineOf(shape)));
    }

    final outlines = BytesBuilder();
    final places = ByteData(4 * (_shapeCount + 1));
    final allWidths = _tables['hmtx']!;
    final widths = ByteData(allWidths.lengthInBytes);
    for (var shape = 0; shape < _shapeCount; shape++) {
      places.setUint32(4 * shape, outlines.length);
      if (!kept.contains(shape)) continue;
      outlines.add(_outlineOf(shape));
      while (outlines.length % 4 != 0) {
        outlines.addByte(0);
      }
      if (shape < _widthCount) {
        widths.setUint32(4 * shape, allWidths.getUint32(4 * shape));
      }
    }
    places.setUint32(4 * _shapeCount, outlines.length);
    // Shapes without a width of their own take the last one.
    final last = 4 * (_widthCount - 1);
    widths.setUint32(last, allWidths.getUint32(last));

    final head = ByteData.sublistView(
      Uint8List.fromList(Uint8List.sublistView(_head)),
    )..setInt16(50, 1);
    return _file({
      // How the shapes are fitted to a coarse screen, for fonts that care.
      for (final tag in const ['cvt ', 'fpgm', 'prep']) tag: ?_tables[tag],
      'glyf': ByteData.sublistView(outlines.takeBytes()),
      'head': head,
      'hhea': _hhea,
      'hmtx': widths,
      'loca': places,
      'maxp': _tables['maxp']!,
    });
  }

  static Uint8List _file(Map<String, ByteData> tables) {
    final tags = tables.keys.toList()..sort();
    final size = tables.values.fold(
      12 + 16 * tags.length,
      (size, table) => size + _padded(table.lengthInBytes),
    );
    final file = Uint8List(size);
    final data = ByteData.sublistView(file);
    var power = 0;
    while (2 << power <= tags.length) {
      power++;
    }
    data
      ..setUint32(0, _version)
      ..setUint16(4, tags.length)
      ..setUint16(6, 16 << power)
      ..setUint16(8, power)
      ..setUint16(10, 16 * tags.length - (16 << power));

    var start = 12 + 16 * tags.length;
    var head = 0;
    for (final (i, tag) in tags.indexed) {
      final table = tables[tag]!;
      final end = start + _padded(table.lengthInBytes);
      file.setAll(start, Uint8List.sublistView(table));
      if (tag == 'head') {
        head = start;
        // It counts itself as nothing.
        data.setUint32(head + 8, 0);
      }
      file.setAll(12 + 16 * i, tag.codeUnits);
      data
        ..setUint32(16 + 16 * i, _sum(data, start, end))
        ..setUint32(20 + 16 * i, start)
        ..setUint32(24 + 16 * i, table.lengthInBytes);
      start = end;
    }
    data.setUint32(head + 8, (0xB1B0AFBA - _sum(data, 0, size)) & 0xFFFFFFFF);
    return file;
  }

  static int _padded(int length) => (length + 3) & ~3;

  static int _sum(ByteData data, int start, int end) {
    var sum = 0;
    for (var at = start; at < end; at += 4) {
      sum = (sum + data.getUint32(at)) & 0xFFFFFFFF;
    }
    return sum;
  }
}
