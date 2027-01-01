import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:duty_it/gen/fonts.gen.dart';

import 'drawn_calendar.dart';

/// How a roster is seen.
enum RosterLook {
  /// As it comes out of a computer.
  capture,

  /// On paper, from a little beside and above it.
  photo,
}

/// What twelve people do in a month of [days], no two of them the same.
List<String> ward(int days, {String cycle = 'DDEENNOODDEOONNOODDDEEOOVO'}) => [
  for (var row = 0; row < 12; row++)
    [for (var day = 0; day < days; day++) cycle[(row * 5 + day) % cycle.length]]
        .join(),
];

/// The roster of a ward as it may hang on its board, drawn for a test. None of
/// it is taken from a real one, and nobody has these names.
class DrawnRoster {
  const DrawnRoster(
    this.year,
    this.month,
    this.rows, {
    this.look = RosterLook.photo,
    this.words = DrawnCalendar.letters,
    this.names = const [],
    this.title,
    this.hasWeekdays = true,
    this.quarters = 0,
    this.struck = const {},
    this.hasNumbers = false,
    this.beyond = 0,
    this.seen,
    this.reds = const {},
    this.teams = 1,
    this.hasGrain = false,
    this.width = 2400,
  });

  final int year;
  final int month;

  /// A letter for each day and person, a dot for none.
  final List<String> rows;
  final RosterLook look;

  /// What is written for each letter.
  final Map<String, String> words;

  /// Who has the rows, by their order. The others are called by a number.
  final List<String> names;

  /// Over the table. Null leaves the month out.
  final String? title;
  final bool hasWeekdays;

  /// How far the phone was turned, in quarters.
  final int quarters;

  /// The days somebody struck out with a pen, by row.
  final Set<(int row, int day)> struck;

  /// Whether everybody's number stands between their name and the days.
  final bool hasNumbers;

  /// How much of the names is beyond the left edge, in days.
  final double beyond;

  /// The days between the edges of the photo, if it cuts off the others. The
  /// first ones take their part of a day along, as in `(from: 5.3, to: 20.8)`.
  final ({double from, double to})? seen;

  /// The days that are printed in red, by row.
  final Set<(int row, int day)> reds;

  /// How many teams share the rows. Each has the dates over its own.
  final int teams;

  /// Whether it was taken off a screen, which leaves faint marks everywhere.
  final bool hasGrain;
  final int width;

  static const _ink = Color(0xFF20232B);
  static const _red = Color(0xFFD0342C);
  static const _paper = Color(0xFFF6F4EE);

  double get _row => width / 48;
  double get _day => width * .84 / 34;
  double get _names => _day * 3;
  double get _beside => _names + (hasNumbers ? _day * 3 : 0);
  int get _days => rows.first.length;

  Future<Uint8List> toPng() async {
    final height = (width * .75).round();
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final left = switch (seen) {
      final seen? => (_left + _beside + (seen.from - 1) * _day).round(),
      null => 0,
    };
    final across = switch (seen) {
      final seen? => ((seen.to - seen.from) * _day).round(),
      null => width,
    };
    final (wide, high) = quarters.isOdd ? (height, across) : (across, height);
    canvas
      ..translate(wide / 2, high / 2)
      ..rotate(quarters * math.pi / 2)
      ..translate(-across / 2 - left, -height / 2)
      ..drawRect(
        Offset.zero & Size(width.toDouble(), height.toDouble()),
        Paint()
          ..color = look == RosterLook.photo ? const Color(0xFF8C7B68) : _paper,
      );
    if (look == RosterLook.photo) canvas.transform(_seen(height));
    _drawTable(canvas, height);

    final picture = recorder.endRecording();
    final image = await picture.toImage(wide, high);
    picture.dispose();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  /// The paper turned a little, its far side smaller than the near one. The
  /// middle of it stays where it is.
  Float64List _seen(int height) {
    const angle = .02;
    final (x, y) = (width / 2, height / 2);
    final (px, py) = (.035 / width, .05 / height);
    final a = math.cos(angle) + x * px;
    final b = -math.sin(angle) + x * py;
    final c = math.sin(angle) + y * px;
    final d = math.cos(angle) + y * py;
    return Float64List.fromList([
      a, c, 0, px, //
      b, d, 0, py,
      0, 0, 1, 0,
      x - a * x - b * y, y - c * x - d * y, 0, 1 - px * x - py * y,
    ]);
  }

  double get _wide => _beside + _day * _days;
  double get _left => beyond > 0 ? -_day * beyond : (width - _wide) / 2;

  void _drawTable(Canvas canvas, int height) {
    final heads = hasWeekdays ? 2 : 1;
    final (wide, left) = (_wide, _left);
    final each = (rows.length / teams).ceil();
    // The line of a row, below the dates of its team and of those before it.
    int lineOf(int index) => index + (index ~/ each + 1) * heads;
    final lines = rows.length + teams * heads;
    final high = _row * lines;
    final top = (height - high) / 2 + _row;
    if (look == RosterLook.photo) {
      canvas.drawRect(
        Rect.fromLTWH(left, top, wide, high).inflate(_row * 2.4),
        Paint()..color = _paper,
      );
    }
    if (title case final title?) {
      _write(canvas, title, Offset(width / 2, top - _row * 1.2), _row * .72);
    }

    final first = DateTime.utc(year, month).weekday % 7;
    const weekdays = ['일', '월', '화', '수', '목', '금', '토'];
    Offset centerOf(int row, int day) =>
        Offset(left + _beside + (day - .5) * _day, top + (row + .5) * _row);
    for (var day = 1; day <= _days; day++) {
      final weekday = (first + day - 1) % 7;
      if (weekday == 0 || weekday == 6) {
        canvas.drawRect(
          Rect.fromLTWH(left + _beside + (day - 1) * _day, top, _day, high),
          Paint()..color = const Color(0xFFE6E3DA),
        );
      }
      for (var team = 0; team < teams; team++) {
        final line = team * (each + heads);
        _write(canvas, '$day', centerOf(line, day), _row * .42);
        if (!hasWeekdays) continue;
        _write(canvas, weekdays[weekday], centerOf(line + 1, day), _row * .4);
      }
    }
    if (hasGrain) _drawGrain(canvas, Rect.fromLTWH(left, top, wide, high));
    for (final (index, duties) in rows.indexed) {
      _write(
        canvas,
        names.elementAtOrNull(index) ??
            '간호사${String.fromCharCode(0xAC00 + index * 588)}',
        Offset(left + _names / 2, top + (lineOf(index) + .5) * _row),
        _row * .42,
      );
      if (hasNumbers) {
        _write(
          canvas,
          '${2101 + index * 37}',
          Offset(left + _names + _day * 1.5, top + (lineOf(index) + .5) * _row),
          _row * .42,
        );
      }
      for (final (at, duty) in duties.split('').indexed) {
        final center = centerOf(lineOf(index), at + 1);
        if (duty != '.') {
          _write(
            canvas,
            words[duty]!,
            center,
            _row * .44,
            color: reds.contains((index, at + 1)) ? _red : _ink,
          );
        }
        if (!struck.contains((index, at + 1))) continue;
        final reach = Offset(_day, _row) * .34;
        canvas.drawLine(
          center - reach,
          center + reach,
          Paint()
            ..color = _red
            ..strokeCap = StrokeCap.round
            ..strokeWidth = _row * .07,
        );
      }
    }

    final line = Paint()
      ..color = _ink
      ..strokeWidth = _row * .04;
    for (var row = 0; row <= lines; row++) {
      final y = top + row * _row;
      canvas.drawLine(Offset(left, y), Offset(left + wide, y), line);
    }
    for (final x in [
      left,
      if (hasNumbers) left + _names,
      for (var day = 0; day <= _days; day++) left + _beside + day * _day,
    ]) {
      canvas.drawLine(Offset(x, top), Offset(x, top + high), line);
    }
  }

  /// Blots as pale as what a screen looks like on a photo, no two alike.
  void _drawGrain(Canvas canvas, Rect area) {
    final random = math.Random(7);
    final paint = Paint()
      ..color = const Color(0x1A20232B)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = _row * .1;
    for (var y = area.top + _row / 2; y < area.bottom; y += _row) {
      for (var x = area.left + _beside + _day / 2; x < area.right; x += _day) {
        Offset near() => Offset(
          x + (random.nextDouble() - .5) * _day * .5,
          y + (random.nextDouble() - .5) * _row * .5,
        );
        canvas.drawLine(near(), near(), paint);
      }
    }
  }

  static void _write(
    Canvas canvas,
    String text,
    Offset center,
    double size, {
    Color color = _ink,
  }) {
    final paragraph =
        (ParagraphBuilder(
                ParagraphStyle(
                  fontFamily: FontFamily.pretendard,
                  fontSize: size,
                  fontWeight: FontWeight.w500,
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
