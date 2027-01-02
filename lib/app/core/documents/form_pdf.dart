import 'dart:math' as math;

import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/documents/pdf_sheet.dart';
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
      plain: PdfFace('F1', plain, FontWeight.w400),
      bold: PdfFace('F2', bold, FontWeight.w600),
    );
    await pdf._drawMissing();
    pdf._setAll();
    return pdf._write();
  }

  static const _sheet = PdfSheet.a4;
  static const _side = 56.69;
  static const _top = 56.69;
  static const _bottom = 62.0;
  static const _labelWidth = 86.0;
  static const _gap = 22.0;

  static const _titleSize = 18.0;
  static const _textSize = 10.5;
  static const _numberSize = 9.0;

  final FormPaper _paper;
  final PdfFace _plain;
  final PdfFace _bold;

  final _sheets = <PdfSheet>[];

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
      sheet.text(number, (_sheet.width - number.width) / 2, _sheet.height - 34);
    }
  }

  /// Takes the next sheet.
  void _turn() {
    _sheets.add(PdfSheet(_sheet));
    _y = _top;
  }

  void _line(PdfLine line, double x) {
    _sheets.last.text(line, x, _y + line.baseline);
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
        sheet.text(line, x + _Row.padding.dx, y + line.baseline);
        y += line.height;
      }
    }
    _y += row.height;
  }

  Uint8List _write() =>
      PdfSheet.write(_sheets, faces: [_plain, _bold], title: _paper.title);
}

/// A label with what was written beside it, broken into lines.
class _Row {
  const _Row(this.label, this.text, {this.least = 1});

  factory _Row.of(FormRow row, PdfFace bold, PdfFace plain) => _Row(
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

  final List<PdfLine> label;
  final List<PdfLine> text;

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
