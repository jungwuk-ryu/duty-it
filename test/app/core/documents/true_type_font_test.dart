import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final file = File('assets/fonts/Pretendard-Regular.ttf').readAsBytesSync();
  final font = TrueTypeFont(file);

  /// The tables of a font file, each by its name.
  Map<String, ByteData> tablesOf(Uint8List file) {
    final data = ByteData.sublistView(file);
    return {
      for (var i = 0; i < data.getUint16(4); i++)
        String.fromCharCodes(
          file,
          12 + 16 * i,
          16 + 16 * i,
        ): ByteData.sublistView(
          file,
          data.getUint32(20 + 16 * i),
          data.getUint32(20 + 16 * i) + data.getUint32(24 + 16 * i),
        ),
    };
  }

  Uint8List outlineOf(Map<String, ByteData> tables, int shape) {
    final isShort = tables['head']!.getInt16(50) == 0;
    int place(int shape) => isShort
        ? 2 * tables['loca']!.getUint16(2 * shape)
        : tables['loca']!.getUint32(4 * shape);
    return Uint8List.sublistView(
      tables['glyf']!,
      place(shape),
      place(shape + 1),
    );
  }

  int sumOf(ByteData data) {
    var sum = 0;
    for (var at = 0; at < data.lengthInBytes; at += 4) {
      sum = (sum + data.getUint32(at)) & 0xFFFFFFFF;
    }
    return sum;
  }

  test('knows the shapes of letters and how wide they are', () {
    final shapes = {
      for (final letter in ['가', '힣', 'A', '1', '○', '℃', '₂', '≥'])
        letter: font.shapeOf(letter.runes.single),
    };
    expect(shapes.values, everyElement(isNotNull));
    expect(shapes.values.toSet(), hasLength(shapes.length));
    // A Korean letter is wider than a figure.
    expect(font.widthOf(shapes['가']!), greaterThan(font.widthOf(shapes['1']!)));
    expect(font.ascent, greaterThan(0));
    expect(font.descent, lessThan(0));

    for (final letter in ['漢', '🙂']) {
      expect(font.shapeOf(letter.runes.single), isNull, reason: letter);
    }
  });

  test('keeps nothing but the shapes that are asked for', () {
    final kept = [for (final letter in '가나A'.runes) font.shapeOf(letter)!];
    final small = font.only(kept);
    expect(small.length, lessThan(file.length ~/ 10));

    final before = tablesOf(file);
    final after = tablesOf(small);
    for (final shape in kept) {
      final outline = outlineOf(after, shape);
      expect(outline, isNotEmpty);
      final old = outlineOf(before, shape);
      expect(outline.sublist(0, old.length), old);
      expect(
        after['hmtx']!.getUint16(4 * shape),
        before['hmtx']!.getUint16(4 * shape),
      );
    }
    expect(outlineOf(after, font.shapeOf('다'.runes.single)!), isEmpty);
    // Shapes keep their numbers.
    expect(after['maxp']!.getUint16(4), before['maxp']!.getUint16(4));
  });

  test('keeps the parts that a shape is put together from', () {
    final before = tablesOf(file);
    // Only of those with parts the number of lines is negative.
    final whole =
        [
          for (var letter = 0xC0; letter < 0x180; letter++)
            ?font.shapeOf(letter),
        ].firstWhere((shape) {
          final outline = outlineOf(before, shape);
          return outline.isNotEmpty &&
              ByteData.sublistView(outline).getInt16(0) < 0;
        });
    final part = ByteData.sublistView(outlineOf(before, whole)).getUint16(12);
    expect(part, isNot(whole));

    final after = tablesOf(font.only([whole]));
    expect(outlineOf(after, whole), isNotEmpty);
    expect(outlineOf(after, part), isNotEmpty);
  });

  test('writes sums that programs check a font by', () {
    final small = font.only([font.shapeOf('가'.runes.single)!]);
    final data = ByteData.sublistView(small);
    expect(small.length % 4, 0);
    expect(sumOf(data), 0xB1B0AFBA);
    final tables = tablesOf(small);
    expect(tables.keys, [...tables.keys]..sort());
    for (var i = 0; i < data.getUint16(4); i++) {
      if (String.fromCharCodes(small, 12 + 16 * i, 16 + 16 * i) == 'head') {
        continue;
      }
      final start = data.getUint32(20 + 16 * i);
      final end = start + ((data.getUint32(24 + 16 * i) + 3) & ~3);
      expect(
        data.getUint32(16 + 16 * i),
        sumOf(ByteData.sublistView(small, start, end)),
      );
    }
  });

  test('refuses a file of another kind', () {
    final other = Uint8List(64)..setAll(0, 'OTTO'.codeUnits);
    expect(() => TrueTypeFont(other), throwsFormatException);
  });
}
