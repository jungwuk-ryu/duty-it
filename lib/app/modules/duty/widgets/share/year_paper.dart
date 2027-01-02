import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/documents/pdf_sheet.dart';
import 'package:duty_it/app/core/documents/print_page.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/duty/duty_year_summary.dart';
import 'package:duty_it/app/core/duty/duty_year_words.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/widgets.dart';

/// A year of the roster on one sheet of paper, the way wards write theirs: a
/// row for each month, a column for each day, and the sums at the end of it.
class YearPaper {
  YearPaper._(
    this._roster,
    this._year,
    this._fonts, {
    required this._today,
    required this._name,
    required this._hasOvertime,
  });

  static PrintPage of(
    DutyRoster roster,
    DutyYearSummary year, {
    required PrintFonts fonts,
    required DateTime today,
    String? name,
    bool hasOvertime = false,
  }) {
    final paper = YearPaper._(
      roster,
      year,
      fonts,
      today: today,
      name: name,
      hasOvertime: hasOvertime,
    ).._draw();
    return PrintPage(title: paper._title, size: _size, marks: paper._marks);
  }

  static final _size = Size(PdfSheet.a4.height, PdfSheet.a4.width);
  static const _side = 36.0;
  static const _monthWidth = 30.0;
  static const _dayWidth = 16.6;
  static const _headHeight = 16.0;
  static const _lineHeight = 15.0;

  static const _ink = AppColors.black;
  static const _quiet = AppColors.g06;
  static const _band = AppColors.g02;
  static const _rule = AppColors.g03;
  late final _duty = DutyColors.light.wearing(OwnColors.of(_roster));

  final DutyRoster _roster;
  final DutyYearSummary _year;
  final PrintFonts _fonts;
  final DateTime _today;
  final String? _name;
  final bool _hasOvertime;

  final _marks = <PrintMark>[];

  static double get _right => _size.width - _side;
  static double get _width => _right - _side;

  String get _title => '${_year.year}년 근무 기록';

  void _box(Rect box, Color color, {double radius = 0}) =>
      _marks.add(PrintBox(box, color, radius: radius));

  void _text(
    String text,
    double x,
    double y, {
    double size = 9,
    Color color = _ink,
    bool isBold = false,
    TextAlign align = TextAlign.left,
  }) => _marks.add(
    PrintText(
      text,
      Offset(x, y),
      size: size,
      color: color,
      isBold: isBold,
      align: align,
    ),
  );

  void _draw() {
    // Some apps show what has no ground on a dark one.
    _box(Offset.zero & _size, AppColors.white);
    _head();
    _figures(84);
    final legend = _legend();
    final holidays = _holidays();
    final facts = _facts();
    final below =
        12 +
        legend.length * _lineHeight +
        (facts.isEmpty ? 0 : 36) +
        (holidays.isEmpty ? 0 : 6 + holidays.length * _lineHeight);
    const top = 136.0;
    final bottom = _size.height - _side - 4;
    // The twelve months and their sum take what room the rest leaves them.
    final row = ((bottom - top - _headHeight - below) / 13).clamp(14.0, 23.0);
    var y = _months(top, row) + 12;
    for (final line in legend) {
      _legendLine(line, y);
      y += _lineHeight;
    }
    if (facts.isNotEmpty) {
      y += 10;
      final width = _width / facts.length;
      for (final (index, (label, value)) in facts.indexed) {
        final x = _side + index * width;
        _text(label, x, y + 7, size: 8, color: _quiet);
        _text(value, x, y + 20, isBold: true);
      }
      y += 26;
    }
    if (holidays.isNotEmpty) {
      y += 6;
      for (final (index, line) in holidays.indexed) {
        _text(line, _side, y + 9, size: 8.5, color: index == 0 ? _ink : _quiet);
        y += _lineHeight;
      }
    }
  }

  void _head() {
    _text(_title, _side, 54, size: 20, isBold: true);
    if (_name case final name? when name.isNotEmpty) {
      _text(name, _right, 54, size: 12, isBold: true, align: TextAlign.right);
    }
    _text(
      [
        '듀잇에 직접 적은 기록',
        '${_today.year}년 ${DutyWords.date(_today)} 기준',
        if (_roster.hasPlans(_year.year, after: _today)) '그 뒤는 예정된 근무',
      ].join(' · '),
      _side,
      71,
      color: _quiet,
    );
  }

  void _figures(double top) {
    int sum(int Function(DutyMonthSummary month) value) => _year.sum(value);
    final figures = [
      ('근무', '${sum((month) => month.workDays)}일'),
      ('쉬는 날', '${sum((month) => month.restDays)}일'),
      ('나이트', '${sum(DutyYearWords.nights)}번'),
      ('한 주 평균', '${DutyYearWords.hoursPerWeek(_year)}시간'),
      (
        '주말·공휴일 근무',
        '${sum((month) => month.knownRedDays)}일 중 '
            '${sum((month) => month.workedRedDays)}일',
      ),
      if (_hasOvertime)
        ('초과 근무', DutyWords.length(sum((month) => month.overtimeMinutes))),
    ];
    const gap = 8.0;
    final width = (_width - gap * (figures.length - 1)) / figures.length;
    for (final (index, (label, value)) in figures.indexed) {
      final x = _side + index * (width + gap);
      _box(Rect.fromLTWH(x, top, width, 40), _band, radius: 8);
      _text(label, x + 11, top + 15, size: 8, color: _quiet);
      _text(value, x + 11, top + 31, size: 13.5, isBold: true);
    }
  }

  late final _sums = <(String, int Function(DutyMonthSummary), bool)>[
    ('데이', (month) => month.countOfKind(DutyKind.day), false),
    ('이브닝', (month) => month.countOfKind(DutyKind.evening), false),
    ('나이트', DutyYearWords.nights, false),
    if (_year.sum(_others) > 0) ('그 밖', _others, false),
    ('오프', (month) => month.offDays, false),
    ('휴가', (month) => month.leaveDays, false),
    ('휴일', (month) => month.workedRedDays, false),
    if (_hasOvertime) ('초과', (month) => month.overtimeMinutes, true),
  ];

  static int _others(DutyMonthSummary month) =>
      month.workDays -
      month.countOfKind(DutyKind.day) -
      month.countOfKind(DutyKind.evening) -
      month.countOfKind(DutyKind.night);

  /// Draws all months, each [height] high, and gives where they end.
  double _months(double top, double height) {
    const days = _side + _monthWidth;
    const sums = days + 31 * _dayWidth;
    final sumWidth = (_right - sums) / _sums.length;
    double middleOf(int index) => sums + (index + .5) * sumWidth;

    for (var day = 1; day <= 31; day++) {
      _text(
        '$day',
        days + (day - .5) * _dayWidth,
        top + 10,
        size: 7.5,
        color: _quiet,
        align: TextAlign.center,
      );
    }
    for (final (index, (label, _, _)) in _sums.indexed) {
      _text(
        label,
        middleOf(index),
        top + 10,
        size: 7.5,
        color: _quiet,
        align: TextAlign.center,
      );
    }

    var y = top + _headHeight;
    void sumsOf(String label, String Function(int index) text) {
      final line = y + height / 2 + 3.2;
      _box(Rect.fromLTWH(_side, y, _width, .5), _rule);
      _text(label, _side, line, isBold: true);
      for (final index in _sums.indexed.map((it) => it.$1)) {
        final value = text(index);
        final isNone = value == '0' || value == '–';
        _text(
          value,
          middleOf(index),
          line,
          color: isNone ? _quiet : _ink,
          isBold: !isNone,
          align: TextAlign.center,
        );
      }
    }

    for (final month in _year.months) {
      sumsOf(
        '${month.month.month}월',
        (index) =>
            // So little of a month is not counted anywhere.
            month.isStarted ? _amount(index, _sums[index].$2(month)) : '–',
      );
      for (final day in DutyRoster.daysOf(month.month)) {
        _day(day, days + (day.day - 1) * _dayWidth, y, height);
      }
      y += height;
    }
    sumsOf('합계', (index) => _amount(index, _year.sum(_sums[index].$2)));
    y += height;
    _box(Rect.fromLTWH(_side, y, _width, .5), _rule);
    return y;
  }

  String _amount(int index, int value) =>
      _sums[index].$3 ? DutyWords.average(value / 60) : '$value';

  void _day(DateTime day, double x, double y, double height) {
    if (KoreanHolidays.isRedDay(day)) {
      _box(Rect.fromLTWH(x, y + .5, _dayWidth, height - .5), _band);
    }
    final type = _roster.typeOn(day);
    if (type == null) return;
    _tile(
      type,
      Rect.fromLTWH(x, y + .5, _dayWidth, height - .5).deflate(1.3),
      size: math.min(9.5, height * .48),
    );
  }

  void _tile(DutyType type, Rect box, {required double size}) {
    final tone = _duty.toneFor(type);
    _box(box, Color.lerp(tone.top, tone.bottom, .5)!, radius: 3.5);
    final letter = DutyLetterText.sizeFor(type.letter, size);
    _text(
      type.letter,
      box.center.dx,
      box.center.dy + letter * .36,
      size: letter,
      color: tone.ink,
      isBold: true,
      align: TextAlign.center,
    );
  }

  /// What a letter stands for, or a remark when there is no type to it.
  List<List<(DutyType?, String)>> _legend() {
    final types =
        {
          for (final month in _year.months)
            for (final day in DutyRoster.daysOf(month.month))
              ?_roster.typeOn(day),
        }.toList()..sort(
          (a, b) =>
              (a.startMinute ?? 1 << 20).compareTo(b.startMinute ?? 1 << 20),
        );
    const most = 24;
    final entries = <(DutyType?, String)>[
      for (final type in types.take(most))
        (type, [type.name, ?DutyWords.hours(type)].join(' ')),
      if (types.length > most) (null, '외 ${types.length - most}개'),
      (null, '회색 칸: 토·일·공휴일, ‘휴일’: 그중 근무한 날'),
      if (_hasOvertime) (null, '‘초과’: 시간'),
    ];
    final lines = <List<(DutyType?, String)>>[[]];
    var x = 0.0;
    for (final entry in entries) {
      final width = _widthOf(entry);
      if (lines.last.isNotEmpty && x + width > _width) {
        lines.add([]);
        x = 0;
      }
      lines.last.add(entry);
      x += width + _legendGap;
    }
    return lines;
  }

  static const _legendGap = 14.0;
  static const _legendTile = 15.0;

  double _widthOf((DutyType?, String) entry) =>
      (entry.$1 == null ? 0 : _legendTile) + _fonts.widthOf(entry.$2, 8.5);

  void _legendLine(List<(DutyType?, String)> line, double y) {
    var x = _side;
    for (final entry in line) {
      final (type, words) = entry;
      if (type != null) {
        _tile(type, Rect.fromLTWH(x, y, 12, 12), size: 7.5);
      }
      _text(
        words,
        x + (type == null ? 0 : _legendTile),
        y + 9,
        size: 8.5,
        color: _quiet,
      );
      x += _widthOf(entry) + _legendGap;
    }
  }

  List<(String, String)> _facts() {
    final balance = _year.offBalance;
    return [
      for (final (what, value) in DutyYearWords.highlights(_year))
        (what.label, value),
      if (_year.complete.isNotEmpty)
        (
          '오프 기준과 비교',
          '${balance == 0 ? '기준만큼' : '${balance.abs()}일 ${balance > 0 ? '더' : '덜'} 받음'}'
              ' (다 채운 ${_year.complete.length}달)',
        ),
    ];
  }

  /// Each holiday with what was on it, over as many lines as it takes.
  List<String> _holidays() {
    final groups = _year.holidayGroups(_roster);
    if (groups.isEmpty) return const [];
    final days = [for (final group in groups) ...group.days];
    final worked = days.where((day) => _roster.typeOn(day)!.isShift).length;
    final lines = ['공휴일 ${days.length}일 중 $worked일 근무'];
    var line = '';
    for (final group in groups) {
      final words =
          '${group.name} ${[for (final day in group.days) '${DutyWords.shortDate(day)} ${_roster.typeOn(day)!.letter}'].join(' ')}';
      final next = line.isEmpty ? words : '$line · $words';
      if (line.isNotEmpty && _fonts.widthOf(next, 8.5) > _width) {
        lines.add(line);
        line = words;
      } else {
        line = next;
      }
    }
    return [...lines, line];
  }
}
