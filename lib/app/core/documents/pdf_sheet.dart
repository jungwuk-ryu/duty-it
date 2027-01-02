import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/documents/pdf_file.dart';
import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// What stands for one letter: a shape of the font, or a picture of what the
/// font does not have.
typedef PdfMark = ({
  String letter,
  int? shape,
  PdfPicture? picture,
  double width,
});

class PdfLine {
  const PdfLine(this.marks, this.face, this.size);

  final List<PdfMark> marks;
  final PdfFace face;
  final double size;

  double get width => marks.fold(0, (sum, mark) => sum + mark.width);
  double get height => size * 1.62;

  /// Where the letters stand, from the top of the line.
  double get baseline =>
      (height + (face.font.ascent + face.font.descent) * face.scale(size)) / 2;
}

/// A font at one of its weights, and what of it was used.
class PdfFace {
  PdfFace(this.name, this.font, this.weight);

  final String name;
  final TrueTypeFont font;
  final FontWeight weight;

  /// The letter for each shape, so that text can be copied out again.
  final _letters = <int, String>{};
  final _pictures = <(String, double), PdfPicture>{};

  bool get isUsed => _letters.isNotEmpty;
  Iterable<PdfPicture> get pictures => _pictures.values;

  /// The size of one unit of the font.
  double scale(double size) => size / font.unitsPerEm;

  int? _shapeOf(String letter) {
    final runes = letter.runes;
    return runes.length == 1 ? font.shapeOf(runes.single) : null;
  }

  /// What takes no room: marks on how a text may break or be joined.
  static final _unseen = RegExp('[\u0000-\u0008\u200B-\u200F\u2060\uFEFF]');

  static Characters _lettersOf(String text) => text
      .replaceAll('\t', '    ')
      .replaceAll('\r', '')
      .characters
      .where((letter) => letter.replaceAll(_unseen, '').isNotEmpty);

  Future<void> drawMissing(String text, double size) async {
    for (final letter in _lettersOf(text)) {
      if (letter == '\n' || _shapeOf(letter) != null) continue;
      if (_pictures.containsKey((letter, size))) continue;
      _pictures[(letter, size)] = await PdfPicture.draw(
        letter,
        size: size,
        weight: weight,
        name: '$name${_pictures.length}',
      );
    }
  }

  PdfMark _markFor(String letter, double size) {
    if (_shapeOf(letter) case final shape?) {
      _letters[shape] ??= letter;
      return (
        letter: letter,
        shape: shape,
        picture: null,
        width: font.widthOf(shape) * scale(size),
      );
    }
    final picture = _pictures[(letter, size)]!;
    return (
      letter: letter,
      shape: null,
      picture: picture,
      width: picture.box.width,
    );
  }

  /// Breaks a text where its words end. Only a word that is longer than a line
  /// goes on in the next one.
  List<PdfLine> lines(String text, double size, double room) {
    final lines = <PdfLine>[];
    for (final part in text.split('\n')) {
      var line = <PdfMark>[];
      var width = 0.0;
      void turn() {
        lines.add(PdfLine(line, this, size));
        line = [];
        width = 0;
      }

      for (final word in part.split(' ')) {
        final marks = [
          for (final letter in _lettersOf(word)) _markFor(letter, size),
        ];
        final length = marks.fold(0.0, (sum, mark) => sum + mark.width);
        if (line.isNotEmpty) {
          final space = _markFor(' ', size);
          if (width + space.width + length > room) {
            turn();
          } else {
            line.add(space);
            width += space.width;
          }
        }
        for (final mark in marks) {
          if (line.isNotEmpty && width + mark.width > room) turn();
          line.add(mark);
          width += mark.width;
        }
      }
      turn();
    }
    return lines;
  }

  /// Puts the font into [file] and returns the number of its object.
  int write(PdfFile file) {
    final shapes = _letters.keys.toList()..sort();
    double parts(int units) => units * 1000 / font.unitsPerEm;
    final outlines = font.only(shapes);
    final name = 'DUTYIT+Pretendard-${weight.value}';
    final program = file.add('/Length1 ${outlines.length}', stream: outlines);
    final about = file.add(
      '/Type/FontDescriptor/FontName/$name/Flags 4/ItalicAngle 0'
      '/FontBBox[${font.box.map((it) => parts(it).round()).join(' ')}]'
      '/Ascent ${parts(font.ascent).round()}'
      '/Descent ${parts(font.descent).round()}'
      '/CapHeight ${parts(font.capHeight).round()}'
      '/StemV ${weight.value ~/ 5}/FontFile2 $program 0 R',
    );
    final widths = [
      for (final shape in shapes)
        '$shape[${PdfFile.length(parts(font.widthOf(shape)))}]',
    ].join();
    final set = file.add(
      '/Type/Font/Subtype/CIDFontType2/BaseFont/$name'
      '/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>'
      '/CIDToGIDMap/Identity/DW 1000/W[$widths]/FontDescriptor $about 0 R',
    );
    final letters = file.add('', stream: _listOfLetters(shapes));
    return file.add(
      '/Type/Font/Subtype/Type0/BaseFont/$name/Encoding/Identity-H'
      '/DescendantFonts[$set 0 R]/ToUnicode $letters 0 R',
    );
  }

  Uint8List _listOfLetters(List<int> shapes) {
    final list = StringBuffer(
      '/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n'
      '/CIDSystemInfo<</Registry(Adobe)/Ordering(UCS)/Supplement 0>>def\n'
      '/CMapName/Adobe-Identity-UCS def\n/CMapType 2 def\n'
      '1 begincodespacerange\n<0000><FFFF>\nendcodespacerange\n',
    );
    // No more than so many may stand in one list.
    const most = 100;
    for (var at = 0; at < shapes.length; at += most) {
      final part = shapes.sublist(at, math.min(at + most, shapes.length));
      list.writeln('${part.length} beginbfchar');
      for (final shape in part) {
        list.writeln(
          '<${PdfFile.hex(shape, 4)}><${PdfFile.hexOf(_letters[shape]!)}>',
        );
      }
      list.writeln('endbfchar');
    }
    list.write(
      'endcmap\nCMapName currentdict/CMap defineresource pop\nend\nend\n',
    );
    return Uint8List.fromList(list.toString().codeUnits);
  }
}

/// A letter as the phone draws it.
class PdfPicture {
  const PdfPicture._(this.name, this.box, this._size, this._dots);

  static Future<PdfPicture> draw(
    String letter, {
    required double size,
    required FontWeight weight,
    required String name,
  }) async {
    // Fine enough for print.
    const sharpness = 5.0;
    final builder =
        ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: TextDirection.ltr))
          ..pushStyle(
            ui.TextStyle(
              color: const Color(0xFF000000),
              fontSize: size * sharpness,
              fontWeight: weight,
            ),
          )
          ..addText(letter);
    final paragraph = builder.build()
      ..layout(const ui.ParagraphConstraints(width: double.infinity));
    final width = math.max(1, paragraph.maxIntrinsicWidth.ceil());
    final height = math.max(1, paragraph.height.ceil());
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawParagraph(paragraph, Offset.zero);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    try {
      final dots = await image.toByteData(
        format: ui.ImageByteFormat.rawStraightRgba,
      );
      return PdfPicture._(
        name,
        Rect.fromLTWH(
          0,
          -paragraph.alphabeticBaseline / sharpness,
          width / sharpness,
          height / sharpness,
        ),
        (width, height),
        Uint8List.sublistView(dots!),
      );
    } finally {
      image.dispose();
      picture.dispose();
      paragraph.dispose();
    }
  }

  final String name;

  /// Where it lies, seen from where the letter stands on the line.
  final Rect box;
  final (int, int) _size;
  final Uint8List _dots;

  int write(PdfFile file) {
    final (width, height) = _size;
    final colors = Uint8List(3 * width * height);
    final alphas = Uint8List(width * height);
    for (var i = 0; i < alphas.length; i++) {
      colors.setRange(3 * i, 3 * i + 3, _dots, 4 * i);
      alphas[i] = _dots[4 * i + 3];
    }
    final about =
        '/Type/XObject/Subtype/Image/Width $width/Height $height'
        '/BitsPerComponent 8';
    final mask = file.add('$about/ColorSpace/DeviceGray', stream: alphas);
    return file.add(
      '$about/ColorSpace/DeviceRGB/SMask $mask 0 R',
      stream: colors,
    );
  }
}

/// What is drawn on one sheet. Places are given from its top left corner, and
/// a PDF counts from the bottom.
class PdfSheet {
  PdfSheet(this.size);

  static const a4 = Size(595.28, 841.89);

  final Size size;
  final _steps = StringBuffer('.25 G .5 w\n');

  Uint8List get _bytes => Uint8List.fromList(_steps.toString().codeUnits);

  /// The file with all [sheets], and with what was used of the [faces].
  static Uint8List write(
    List<PdfSheet> sheets, {
    required List<PdfFace> faces,
    required String title,
  }) {
    final file = PdfFile();
    final root = file.promise();
    final pages = file.promise();
    final fonts = [
      for (final face in faces)
        if (face.isUsed) '/${face.name} ${face.write(file)} 0 R',
    ].join();
    final pictures = [
      for (final face in faces)
        for (final picture in face.pictures)
          '/${picture.name} ${picture.write(file)} 0 R',
    ].join();
    final ids = [
      for (final sheet in sheets)
        file.add(
          '/Type/Page/Parent $pages 0 R'
          '/MediaBox[0 0 ${sheet.size.width} ${sheet.size.height}]'
          '/Resources<</Font<<$fonts>>/XObject<<$pictures>>>>'
          '/Contents ${file.add('', stream: sheet._bytes)} 0 R',
        ),
    ];
    file
      ..keep(
        pages,
        '/Type/Pages/Count ${ids.length}'
        '/Kids[${ids.map((id) => '$id 0 R').join(' ')}]',
      )
      ..keep(
        root,
        '/Type/Catalog/Pages $pages 0 R/Lang(ko-KR)'
        '/ViewerPreferences<</DisplayDocTitle true>>',
      );
    return file.close(
      root: root,
      info: file.add('/Title${PdfFile.text(title)}'),
    );
  }

  String _place(double x, double y) =>
      '${PdfFile.length(x)} ${PdfFile.length(size.height - y)}';

  static String _ink(Color color) =>
      [color.r, color.g, color.b].map(PdfFile.length).join(' ');

  void box(Rect box, {bool isFilled = false}) {
    final shape =
        '${_place(box.left, box.bottom)} ${PdfFile.length(box.width)} '
        '${PdfFile.length(box.height)} re';
    _steps.writeln(isFilled ? '.95 g $shape B 0 g' : '$shape S');
  }

  /// Fills [box] with [color], without a line around it.
  void fill(Rect box, Color color, {double radius = 0}) {
    final r = math.min(radius, box.shortestSide / 2);
    final shape = StringBuffer();
    if (r <= 0) {
      shape.write(
        '${_place(box.left, box.bottom)} ${PdfFile.length(box.width)} '
        '${PdfFile.length(box.height)} re',
      );
    } else {
      // As far as the handles of a curve go for it to pass for a circle.
      final k = r * (1 - .5523);
      final Rect(:left, :top, :right, :bottom) = box;
      shape.write('${_place(left + r, top)} m ');
      for (final (x, y, corner) in [
        (
          right - r,
          top,
          [(right - k, top), (right, top + k), (right, top + r)],
        ),
        (
          right,
          bottom - r,
          [(right, bottom - k), (right - k, bottom), (right - r, bottom)],
        ),
        (
          left + r,
          bottom,
          [(left + k, bottom), (left, bottom - k), (left, bottom - r)],
        ),
        (left, top + r, [(left, top + k), (left + k, top), (left + r, top)]),
      ]) {
        shape.write('${_place(x, y)} l ');
        shape.write(corner.map((at) => _place(at.$1, at.$2)).join(' '));
        shape.write(' c ');
      }
      shape.write('h');
    }
    _steps.writeln('${_ink(color)} rg $shape f 0 g');
  }

  /// Writes [line] with its letters standing at [y], in black or in [color].
  void text(PdfLine line, double x, double y, {Color? color}) {
    final font = '/${line.face.name} ${PdfFile.length(line.size)} Tf';
    final shapes = StringBuffer();
    var start = x;
    void flush() {
      if (shapes.isEmpty) return;
      _steps.writeln('BT $font ${_place(start, y)} Td <$shapes> Tj ET');
      shapes.clear();
    }

    if (color != null) _steps.writeln('${_ink(color)} rg');
    for (final (:letter, :shape, :picture, :width) in line.marks) {
      if (shape != null) {
        if (shapes.isEmpty) start = x;
        shapes.write(PdfFile.hex(shape, 4));
      } else if (picture != null) {
        flush();
        final box = picture.box.shift(Offset(x, y));
        // Whoever copies it gets the letter.
        _steps.writeln(
          '/Span<</ActualText${PdfFile.text(letter)}>>BDC q '
          '${PdfFile.length(box.width)} 0 0 ${PdfFile.length(box.height)} '
          '${_place(box.left, box.bottom)} cm /${picture.name} Do Q EMC',
        );
      }
      x += width;
    }
    flush();
    if (color != null) _steps.writeln('0 g');
  }
}
