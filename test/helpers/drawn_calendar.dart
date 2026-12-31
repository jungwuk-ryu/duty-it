import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/services.dart';

/// How a calendar shows the duty of a day.
enum MarkLook {
  pill,
  bar,
  square,

  /// As wide as the cell, with some of the ground above and below it.
  tile,
  circle,
  soft,
  outline,
  writing,
  tint,
  color,
}

/// A month as a calendar app may show it, drawn for a test. None of it is
/// taken from a real one.
class DrawnCalendar {
  const DrawnCalendar(
    this.year,
    this.month,
    this.duties, {
    this.look = MarkLook.pill,
    this.words = letters,
    this.title,
    this.isDark = false,
    this.startsOnMonday = false,
    this.inOneColor = false,
    this.hasNotes = false,
    this.coveredDay,
    this.isByHand = false,
    this.width = 1170,
  });

  /// Loads the font of the app, which stands in for the phone's own.
  static Future<void> loadFont() async {
    final loader = FontLoader(FontFamily.pretendard);
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      loader.addFont(
        File('assets/fonts/Pretendard-$weight.ttf')
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
    }
    await loader.load();
  }

  static const letters = {
    'D': 'D', 'E': 'E', 'N': 'N', 'O': 'O', //
    'V': 'V', 'T': 'T', 'M': 'M', 'X': 'X',
  };
  static const syllables = {
    'D': '데이', 'E': '이브', 'N': '나이트', 'O': '오프', //
    'V': '연차', 'T': '교육', 'M': '미드', 'X': '수혈',
  };

  final int year;
  final int month;

  /// A letter for each day, a dot for none.
  final String duties;
  final MarkLook look;

  /// What is written for each letter.
  final Map<String, String> words;

  /// Null leaves the month out.
  final String? title;
  final bool isDark;
  final bool startsOnMonday;
  final bool inOneColor;

  /// Small writing under some of the days, and holidays.
  final bool hasNotes;

  /// A day a button floats over.
  final int? coveredDay;

  /// Whether the phone writes its dates as if by hand, in a font of its own:
  /// they lean, and every 1 stands on a foot.
  final bool isByHand;
  final double width;

  static const _colors = {
    'D': (Color(0xFFFFD66B), Color(0xFF5B4300)),
    'E': (Color(0xFFFF9E80), Color(0xFF5E1D08)),
    'N': (Color(0xFF6C7BD9), Color(0xFFFFFFFF)),
    'O': (Color(0xFFB7E4C7), Color(0xFF1B4D2E)),
    'V': (Color(0xFFE5B8F4), Color(0xFF4F1C63)),
    'T': (Color(0xFF90CAF9), Color(0xFF0D3C61)),
    'M': (Color(0xFFA7C7C2), Color(0xFF123A35)),
    'X': (Color(0xFFD0A98F), Color(0xFF3F2412)),
  };

  double get _unit => width / 390;
  Color get _ground =>
      isDark ? const Color(0xFF16171A) : const Color(0xFFFFFFFF);
  Color get _ink => isDark ? const Color(0xFFF1F1F3) : const Color(0xFF22242A);

  Future<Uint8List> toPng() async {
    final u = _unit;
    final lead =
        (DateTime.utc(year, month).weekday - (startsOnMonday ? 1 : 0)) % 7;
    final rows = ((lead + duties.length) / 7).ceil();
    final cell = Size(width / 7, 88 * u);
    final top = 150 * u;
    final height = top + rows * cell.height + 90 * u;

    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(Offset.zero & Size(width, height), Paint()..color = _ground);
    _write(canvas, '9:41', Offset(46 * u, 22 * u), 15 * u, _ink, isBold: true);
    if (title case final title?) {
      _write(
        canvas,
        title,
        Offset(width / 2, 80 * u),
        21 * u,
        _ink,
        isBold: true,
      );
    }
    const names = ['일', '월', '화', '수', '목', '금', '토'];
    for (var i = 0; i < 7; i++) {
      final weekday = (i + (startsOnMonday ? 1 : 0)) % 7;
      _write(
        canvas,
        names[weekday],
        Offset((i + .5) * cell.width, 126 * u),
        11.5 * u,
        _dateColor(weekday, isName: true),
      );
    }
    for (final (index, duty) in duties.split('').indexed) {
      final place = index + lead;
      final box =
          Offset(place % 7 * cell.width, top + place ~/ 7 * cell.height) & cell;
      _drawDay(canvas, index + 1, duty, box, place % 7);
    }
    if (coveredDay case final day?) {
      final place = day - 1 + lead;
      canvas.drawCircle(
        Offset(
          (place % 7 + .5) * cell.width,
          top + (place ~/ 7 + .55) * cell.height,
        ),
        29 * u,
        Paint()..color = const Color(0xFF2F7F77),
      );
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width.round(), height.round());
    picture.dispose();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  Color _dateColor(int weekday, {bool isName = false}) => switch (weekday) {
    0 => const Color(0xFFE5484D),
    6 => const Color(0xFF3B6FE0),
    _ => isName ? const Color(0xFF8B8F99) : _ink,
  };

  void _drawDay(Canvas canvas, int day, String duty, Rect box, int column) {
    final u = _unit;
    final (fill, letter) = _colors[duty] ?? (_ground, _ink);
    if (duty != '.' && (look == MarkLook.tint || look == MarkLook.color)) {
      canvas.drawRect(box.deflate(u), Paint()..color = fill);
    }
    final isTinted =
        duty != '.' && (look == MarkLook.tint || look == MarkLook.color);
    final dateColor = isTinted
        ? letter
        : _dateColor((column + (startsOnMonday ? 1 : 0)) % 7);
    final date = Offset(box.center.dx, box.top + 15 * u);
    if (isByHand) {
      _writeByHand(canvas, day, date, dateColor);
    } else {
      _write(canvas, '$day', date, 13 * u, dateColor, isBold: true);
    }
    if (hasNotes && day % 5 == 0) {
      _write(
        canvas,
        day % 2 == 0 ? '치과 3시' : '생일',
        Offset(box.center.dx, box.top + 68 * u),
        9 * u,
        const Color(0xFF8B8F99),
      );
    }
    if (duty == '.' || look == MarkLook.color) return;

    final word = words[duty]!;
    final center = Offset(box.center.dx, box.top + 43 * u);
    final paint = Paint()..color = fill;
    final size = word.length > 1 ? 11 * u : 15 * u;
    final onGround = inOneColor
        ? _ink
        : Color.lerp(fill, isDark ? _ink : const Color(0xFF000000), .35)!;
    switch (look) {
      case MarkLook.pill ||
          MarkLook.bar ||
          MarkLook.square ||
          MarkLook.tile ||
          MarkLook.soft:
        final area = Rect.fromCenter(
          center: center.translate(0, look == MarkLook.tile ? 6 * u : 0),
          width: switch (look) {
            MarkLook.square => 34 * u,
            MarkLook.bar => box.width - u,
            MarkLook.tile => box.width - 4 * u,
            _ => box.width - 8 * u,
          },
          height: switch (look) {
            MarkLook.square => 34 * u,
            MarkLook.tile => 46 * u,
            _ => 24 * u,
          },
        );
        if (look == MarkLook.soft) {
          paint.color = isDark
              ? const Color(0xFF2B2E36)
              : const Color(0xFFF0F1F4);
        }
        canvas.drawRRect(
          RRect.fromRectXY(
            area,
            look == MarkLook.bar ? 2 * u : 8 * u,
            look == MarkLook.bar ? 2 * u : 8 * u,
          ),
          paint,
        );
        _write(
          canvas,
          word,
          area.center,
          size,
          look == MarkLook.soft ? onGround : letter,
          isBold: true,
        );
      case MarkLook.circle:
        canvas.drawCircle(center, 18 * u, paint);
        _write(canvas, word, center, size, letter, isBold: true);
      case MarkLook.outline:
        canvas.drawRRect(
          RRect.fromRectXY(
            Rect.fromCenter(
              center: center,
              width: box.width - 8 * u,
              height: 24 * u,
            ),
            7 * u,
            7 * u,
          ),
          Paint()
            ..color = onGround
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3 * u,
        );
        _write(canvas, word, center, size, onGround, isBold: true);
      case MarkLook.writing || MarkLook.tint:
        _write(
          canvas,
          word,
          center,
          size,
          look == MarkLook.tint ? letter : onGround,
          isBold: true,
        );
      case MarkLook.color:
        break;
    }
  }

  void _writeByHand(Canvas canvas, int day, Offset center, Color color) {
    final u = _unit;
    final digits = '$day'.split('');
    for (final (index, digit) in digits.indexed) {
      final x = (index - (digits.length - 1) / 2) * 9.5 * u;
      canvas
        ..save()
        ..translate(center.dx + x, center.dy)
        ..skew(-.16, 0)
        ..scale(.86, 1.05);
      _write(canvas, digit, Offset.zero, 13 * u, color);
      if (digit == '1') {
        canvas.drawLine(
          Offset(-2.6 * u, 4.4 * u),
          Offset(3.6 * u, 4.4 * u),
          Paint()
            ..color = color
            ..strokeWidth = 1.1 * u,
        );
      }
      canvas.restore();
    }
  }

  static void _write(
    Canvas canvas,
    String text,
    Offset center,
    double size,
    Color color, {
    bool isBold = false,
  }) {
    final paragraph =
        (ParagraphBuilder(
                ParagraphStyle(
                  fontFamily: FontFamily.pretendard,
                  fontSize: size,
                  fontWeight: isBold ? FontWeight.w600 : FontWeight.w400,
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

/// A picture that is no calendar: soft blots and lines, as in a photo.
Future<Uint8List> drawSomethingElse() async {
  final random = math.Random(7);
  final recorder = PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      const Rect.fromLTWH(0, 0, 900, 1200),
      Paint()..color = const Color(0xFFD9CDBD),
    );
  for (var i = 0; i < 60; i++) {
    canvas.drawCircle(
      Offset(random.nextDouble() * 900, random.nextDouble() * 1200),
      10 + random.nextDouble() * 120,
      Paint()
        ..color = Color(0xFF000000 | random.nextInt(0xFFFFFF)).withAlpha(120),
    );
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(900, 1200);
  final bytes = await image.toByteData(format: ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}
