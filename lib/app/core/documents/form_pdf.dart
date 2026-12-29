import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/documents/pdf_file.dart';
import 'package:duty_it/app/core/documents/true_type_font.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Sets a [FormPaper] on sheets of A4, as text that can be searched and copied.
///
/// All measures are in points, the unit of a PDF. A form is short, and nothing
/// but tables, so that this takes less than it would to carry a whole library
/// along.
class FormPdf {
  FormPdf._(this._paper, {required this._plain, required this._bold});

  /// The file for [paper]. Both fonts go into it with the letters it uses.
  static Future<Uint8List> of(
    FormPaper paper, {
    required TrueTypeFont plain,
    required TrueTypeFont bold,
  }) async {
    final pdf = FormPdf._(
      paper,
      plain: _Face('F1', plain, FontWeight.w400),
      bold: _Face('F2', bold, FontWeight.w600),
    );
    await pdf._drawMissing();
    pdf._setAll();
    return pdf._write();
  }

  static const _sheet = Size(595.28, 841.89);
  static const _side = 56.69;
  static const _top = 56.69;
  static const _bottom = 62.0;
  static const _labelWidth = 86.0;
  static const _gap = 22.0;

  static const _titleSize = 18.0;
  static const _textSize = 10.5;
  static const _numberSize = 9.0;

  final FormPaper _paper;
  final _Face _plain;
  final _Face _bold;

  final _sheets = <_Sheet>[];

  /// How far the last sheet is filled, from its top.
  double _y = 0;

  static double get _width => _sheet.width - 2 * _side;
  static double get _room => _sheet.height - _top - _bottom;
  double get _left => _top + _room - _y;

  /// Draws the letters that the fonts do not have, the way the phone shows
  /// them: Chinese characters and faces, mostly.
  Future<void> _drawMissing() async {
    await _bold.drawMissing(_paper.title, _titleSize);
    await _plain.drawMissing(_paper.owner, _textSize);
    for (final row in _paper.tables.expand((table) => table)) {
      await _bold.drawMissing(row.label, _textSize);
      await _plain.drawMissing(row.text, _textSize);
    }
  }

  void _setAll() {
    _turn();
    final title = _bold.lines(_paper.title, _titleSize, _width);
    for (final line in title) {
      _line(line, _side + (_width - line.width) / 2);
    }
    if (_paper.owner.isNotEmpty) {
      _y += 8;
      for (final line in _plain.lines(_paper.owner, _textSize, _width)) {
        _line(line, _side + _width - line.width);
      }
    }
    _y += _paper.owner.isEmpty ? 14 : 8;
    for (final (i, table) in _paper.tables.indexed) {
      if (i > 0) _y += _gap;
      _table([for (final row in table) _Row.of(row, _bold, _plain)]);
    }
    if (_sheets.length < 2) return;
    for (final (i, sheet) in _sheets.indexed) {
      final number = _plain
          .lines('${i + 1} / ${_sheets.length}', _numberSize, _width)
          .single;
      sheet.write(
        number,
        (_sheet.width - number.width) / 2,
        _sheet.height - 34,
      );
    }
  }

  /// Takes the next sheet.
  void _turn() {
    _sheets.add(_Sheet());
    _y = _top;
  }

  void _line(_Line line, double x) {
    _sheets.last.write(line, x, _y + line.baseline);
    _y += line.height;
  }

  /// A table stays in one piece where a sheet has room for it.
  void _table(List<_Row> rows) {
    final height = rows.fold(0.0, (sum, row) => sum + row.height);
    if (height > _left && _y > _top + _room / 3) _turn();
    for (var row in rows) {
      while (row.height > _left) {
        final count = row.linesIn(_left);
        // One line alone is hard to read on from, and one that only wants more
        // room below its words gets it on the next sheet.
        final isWorthIt = count >= 2 && count < row.text.length;
        if (!isWorthIt && _y > _top) {
          _turn();
          continue;
        }
        if (!isWorthIt) break;
        final (head, tail) = row.cut(count);
        _row(head);
        _turn();
        row = tail;
      }
      _row(row);
    }
  }

  void _row(_Row row) {
    final sheet = _sheets.last;
    const text = _side + _labelWidth;
    sheet
      ..box(Rect.fromLTWH(_side, _y, _labelWidth, row.height), isFilled: true)
      ..box(Rect.fromLTWH(text, _y, _width - _labelWidth, row.height));
    for (final (lines, x) in [(row.label, _side), (row.text, text)]) {
      var y = _y + _Row.padding.dy;
      for (final line in lines) {
        sheet.write(line, x + _Row.padding.dx, y + line.baseline);
        y += line.height;
      }
    }
    _y += row.height;
  }

  Uint8List _write() {
    final file = PdfFile();
    final root = file.promise();
    final pages = file.promise();
    final faces = [
      for (final face in [_plain, _bold])
        if (face.isUsed) '/${face.name} ${face.write(file)} 0 R',
    ].join();
    final pictures = [
      for (final face in [_plain, _bold])
        for (final picture in face.pictures)
          '/${picture.name} ${picture.write(file)} 0 R',
    ].join();
    final sheets = [
      for (final sheet in _sheets)
        file.add(
          '/Type/Page/Parent $pages 0 R'
          '/MediaBox[0 0 ${_sheet.width} ${_sheet.height}]'
          '/Resources<</Font<<$faces>>/XObject<<$pictures>>>>'
          '/Contents ${file.add('', stream: sheet.bytes)} 0 R',
        ),
    ];
    file
      ..keep(
        pages,
        '/Type/Pages/Count ${sheets.length}'
        '/Kids[${sheets.map((id) => '$id 0 R').join(' ')}]',
      )
      ..keep(
        root,
        '/Type/Catalog/Pages $pages 0 R/Lang(ko-KR)'
        '/ViewerPreferences<</DisplayDocTitle true>>',
      );
    return file.close(
      root: root,
      info: file.add('/Title${PdfFile.text(_paper.title)}'),
    );
  }
}

/// A label with what was written beside it, broken into lines.
class _Row {
  const _Row(this.label, this.text, {this.least = 1});

  factory _Row.of(FormRow row, _Face bold, _Face plain) => _Row(
    bold.lines(
      row.label,
      FormPdf._textSize,
      FormPdf._labelWidth - 2 * padding.dx,
    ),
    plain.lines(
      row.text,
      FormPdf._textSize,
      FormPdf._width - FormPdf._labelWidth - 2 * padding.dx,
    ),
    least: row.lines,
  );

  static const padding = Offset(9, 7);

  final List<_Line> label;
  final List<_Line> text;

  /// The room it takes even with less in it.
  final int least;

  /// They are all of one size.
  double _heightOf(int lines) => lines * text.first.height + 2 * padding.dy;

  double get height =>
      _heightOf([label.length, text.length, least].reduce(math.max));

  /// How many lines of the text fit into [height], beside the whole label.
  int linesIn(double height) => _heightOf(label.length) > height
      ? 0
      : ((height - 2 * padding.dy) / text.first.height).floor();

  /// Both parts are labelled.
  (_Row, _Row) cut(int count) =>
      (_Row(label, text.sublist(0, count)), _Row(label, text.sublist(count)));
}

/// What stands for one letter: a shape of the font, or a picture of what the
/// font does not have.
typedef _Mark = ({String letter, int? shape, _Picture? picture, double width});

class _Line {
  const _Line(this.marks, this.face, this.size);

  final List<_Mark> marks;
  final _Face face;
  final double size;

  double get width => marks.fold(0, (sum, mark) => sum + mark.width);
  double get height => size * 1.62;

  /// Where the letters stand, from the top of the line.
  double get baseline =>
      (height + (face.font.ascent + face.font.descent) * face.scale(size)) / 2;
}

/// A font at one of its weights, and what of it was used.
class _Face {
  _Face(this.name, this.font, this.weight);

  final String name;
  final TrueTypeFont font;
  final FontWeight weight;

  /// The letter for each shape, so that text can be copied out again.
  final _letters = <int, String>{};
  final _pictures = <(String, double), _Picture>{};

  bool get isUsed => _letters.isNotEmpty;
  Iterable<_Picture> get pictures => _pictures.values;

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
      _pictures[(letter, size)] = await _Picture.draw(
        letter,
        size: size,
        weight: weight,
        name: '$name${_pictures.length}',
      );
    }
  }

  _Mark _markFor(String letter, double size) {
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
  List<_Line> lines(String text, double size, double room) {
    final lines = <_Line>[];
    for (final part in text.split('\n')) {
      var line = <_Mark>[];
      var width = 0.0;
      void turn() {
        lines.add(_Line(line, this, size));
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
class _Picture {
  const _Picture._(this.name, this.box, this._size, this._dots);

  static Future<_Picture> draw(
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
      return _Picture._(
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
class _Sheet {
  final _steps = StringBuffer('.25 G .5 w\n');

  Uint8List get bytes => Uint8List.fromList(_steps.toString().codeUnits);

  static String _place(double x, double y) =>
      '${PdfFile.length(x)} ${PdfFile.length(FormPdf._sheet.height - y)}';

  void box(Rect box, {bool isFilled = false}) {
    final shape =
        '${_place(box.left, box.bottom)} ${PdfFile.length(box.width)} '
        '${PdfFile.length(box.height)} re';
    _steps.writeln(isFilled ? '.95 g $shape B 0 g' : '$shape S');
  }

  /// Writes [line] with its letters standing at [y].
  void write(_Line line, double x, double y) {
    final font = '/${line.face.name} ${PdfFile.length(line.size)} Tf';
    final shapes = StringBuffer();
    var start = x;
    void flush() {
      if (shapes.isEmpty) return;
      _steps.writeln('BT $font ${_place(start, y)} Td <$shapes> Tj ET');
      shapes.clear();
    }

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
  }
}
