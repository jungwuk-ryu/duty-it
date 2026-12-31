import 'dart:typed_data';
import 'dart:ui';

import 'package:duty_it/gen/fonts.gen.dart';

/// The roster of a ward as an app may show it, drawn for a test: each duty on a
/// tile of its own, with the number of the team behind the shift, and hardly a
/// line between them. It is a capture of nothing but the table, so its first
/// row and its last one end where the picture does.
class DrawnTiles {
  const DrawnTiles(this.year, this.month, this.rows, {this.width = 2000});

  final int year;
  final int month;

  /// A letter for each day and person: D, E, N, O for a day off, and X for one
  /// after nights.
  final List<String> rows;
  final double width;

  static const _tiles = {
    'D': (Color(0xFF5B85EA), Color(0xFFFFFFFF)),
    'E': (Color(0xFFE2A64A), Color(0xFFFFFFFF)),
    'N': (Color(0xFF9B59B0), Color(0xFFFFFFFF)),
    'O': (Color(0xFFDDFBE8), Color(0xFF2F7D4F)),
    'X': (Color(0xFFECECF8), Color(0xFF454B66)),
  };

  /// How many people a team has.
  static const _team = 4;

  String _wordOf(String duty, int row) => switch (duty) {
    'O' => 'OF',
    'X' => 'NO',
    // Somebody above all teams belongs to none.
    _ => row == 0 ? duty : '$duty${1 + (row - 1) ~/ _team}',
  };

  Future<Uint8List> toPng() async {
    final names = width * .105;
    final sums = width * .1;
    final days = rows.first.length;
    final wide = (width - names - sums) / days;
    final high = wide * .74;
    final heads = high * 2.4;
    final height = heads + high * rows.length;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(
        Offset.zero & Size(width, height),
        Paint()..color = const Color(0xFFFFFFFF),
      );

    final first = DateTime.utc(year, month).weekday % 7;
    final faint = Paint()
      ..color = const Color(0xFFEDEDF2)
      ..strokeWidth = 1;
    final strong = Paint()
      ..color = const Color(0xFF6B7080)
      ..strokeWidth = width * .001;
    for (var day = 1; day <= days; day++) {
      final weekday = (first + day - 1) % 7;
      final left = names + (day - 1) * wide;
      if (weekday == 0 || weekday == 6) {
        canvas.drawRect(
          Rect.fromLTWH(left, 0, wide, height),
          Paint()..color = const Color(0xFFFFF3F3),
        );
      }
      canvas.drawLine(Offset(left, 0), Offset(left, height), faint);
      final middle = left + wide / 2;
      _write(
        canvas,
        const ['일', '월', '화', '수', '목', '금', '토'][weekday],
        Offset(middle, high * .4),
        high * .28,
        const Color(0xFF55596A),
      );
      _write(
        canvas,
        '$day',
        Offset(middle, high * .95),
        high * .36,
        const Color(0xFF1D2030),
      );
      // How many are there on each shift.
      _write(
        canvas,
        '6/6/4',
        Offset(middle, high * 1.9),
        high * .28,
        const Color(0xFF7B8CC0),
      );
    }
    for (final (row, duties) in rows.indexed) {
      final top = heads + row * high;
      canvas.drawLine(Offset(0, top), Offset(width, top), faint);
      _write(
        canvas,
        '간호사${row + 1}',
        Offset(names * .5, top + high / 2),
        high * .36,
        const Color(0xFF1D2030),
      );
      _write(
        canvas,
        'D8 E8 N5',
        Offset(width - sums / 2, top + high / 2),
        high * .34,
        const Color(0xFF7B8CC0),
      );
      for (final (index, duty) in duties.split('').indexed) {
        final (color, ink) = _tiles[duty]!;
        final cell = Rect.fromLTWH(names + index * wide, top, wide, high);
        canvas.drawRRect(
          RRect.fromRectXY(
            Rect.fromCenter(
              center: cell.center,
              width: wide * .8,
              height: high * .84,
            ),
            high * .16,
            high * .16,
          ),
          Paint()..color = color,
        );
        _write(canvas, _wordOf(duty, row), cell.center, high * .4, ink);
      }
      if (row % _team == 1) {
        canvas.drawLine(Offset(0, top), Offset(width, top), strong);
      }
    }
    canvas.drawLine(Offset(0, high * 1.35), Offset(width, high * 1.35), strong);

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.round(), height.round());
    picture.dispose();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  static void _write(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    Color color,
  ) {
    final paragraph =
        (ParagraphBuilder(
                ParagraphStyle(
                  fontFamily: FontFamily.pretendard,
                  fontSize: size,
                  fontWeight: FontWeight.w700,
                ),
              )
              ..pushStyle(TextStyle(color: color))
              ..addText(text))
            .build()
          ..layout(const ParagraphConstraints(width: double.infinity));
    canvas.drawParagraph(
      paragraph,
      center - Offset(paragraph.maxIntrinsicWidth / 2, paragraph.height / 2),
    );
    paragraph.dispose();
  }
}
