import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_expressions.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_style.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/material.dart';

/// What the server drew from the roster. It stays as the roster was when it
/// was asked of, however the days have changed since.
sealed class DutyWidgetData {
  const DutyWidgetData({required this.today});

  /// The nodes that hold one.
  static const nodeTypes = {'duty_month', 'days_off'};

  /// Null where this app could not draw all of [node], as for a kind of duty
  /// it does not know.
  static DutyWidgetData? read(Map<String, dynamic> node) =>
      switch (node['type']) {
        'duty_month' => DutyMonthData._read(node),
        'days_off' => DaysOffData._read(node),
        _ => null,
      };

  /// The day it was asked, if the server says so.
  final DateTime? today;

  /// Whether that is still so, in Korea. What counts from a day is not said
  /// after it.
  bool get isOfToday => today == _dayOf(ExpressionDate.today());

  /// What stands beside the title.
  String get beside;

  /// The same for screen readers, or null where the drawing says it.
  String? get spokenBeside;

  static DateTime _dayOf(ExpressionDate date) =>
      DateTime.utc(date.year, date.month, date.day);

  static DateTime? _day(Object? value) =>
      switch (ExpressionDate.tryParse(asText(value) ?? '')) {
        final date? => _dayOf(date),
        null => null,
      };

  static String _nameOf(DutyKind kind) =>
      DutyType.builtIn.where((type) => type.kind == kind).firstOrNull?.name ??
      kind.label;
}

/// How often a duty comes in a month, day by day.
final class DutyMonthData extends DutyWidgetData {
  const DutyMonthData._({
    required super.today,
    required this.month,
    required this.kind,
    required this.finished,
    required this.left,
  });

  static DutyMonthData? _read(Map<String, dynamic> node) {
    final month = DutyWidgetData._day('${asText(node['month'])}-01');
    final kind = _kinds[asText(node['kind'])];
    final finished = _days(node['finished']);
    final left = _days(node['left']);
    if (month == null || kind == null || finished == null || left == null) {
      return null;
    }
    return DutyMonthData._(
      today: DutyWidgetData._day(node['today']),
      month: month,
      kind: kind,
      finished: finished,
      left: left,
    );
  }

  static const _kinds = {
    'day': DutyKind.day,
    'evening': DutyKind.evening,
    'night': DutyKind.night,
    'off': DutyKind.off,
    'education': DutyKind.education,
    'call': DutyKind.call,
  };

  /// In order, or null if one does not read.
  static List<DateTime>? _days(Object? value) {
    final days = [
      for (final day in asJsonList(value)) DutyWidgetData._day(day),
    ];
    return days.contains(null) ? null : (days.nonNulls.toList()..sort());
  }

  final DateTime month;
  final DutyKind kind;
  final List<DateTime> finished;
  final List<DateTime> left;

  String get name => DutyWidgetData._nameOf(kind);
  String get finishedLabel => '${kind.isOff ? '지난' : '끝난'} $name';
  String get leftLabel => '남은 $name';

  @override
  String get beside => DutyWords.dayList([...finished, ...left]);

  @override
  String? get spokenBeside => null;

  String get spoken => [
    if (finished.isNotEmpty) '$finishedLabel ${DutyWords.dayList(finished)}',
    if (left.isNotEmpty) '$leftLabel ${DutyWords.dayList(left)}',
  ].join(', ');
}

/// A stretch of days off, with the duty before and the one after it.
final class DaysOffData extends DutyWidgetData {
  const DaysOffData._({
    required super.today,
    required this.from,
    required this.to,
    required this.strip,
  });

  static DaysOffData? _read(Map<String, dynamic> node) {
    final from = DutyWidgetData._day(node['from']);
    final to = DutyWidgetData._day(node['to']);
    final strip = [for (final raw in asJsonList(node['strip'])) _duty(raw)];
    if (from == null ||
        to == null ||
        to.isBefore(from) ||
        strip.isEmpty ||
        strip.contains(null)) {
      return null;
    }
    return DaysOffData._(
      today: DutyWidgetData._day(node['today']),
      from: from,
      to: to,
      strip: strip.nonNulls.toList(),
    );
  }

  static (DateTime, DutyType)? _duty(Object? raw) {
    final node = asJsonMap(raw);
    final day = DutyWidgetData._day(node?['date']);
    final letter = asText(node?['letter'])?.trim() ?? '';
    if (day == null || letter.isEmpty) return null;
    final kind = DutyKind.fromCode(asText(node?['kind']));
    return (
      day,
      DutyType(
        id: letter,
        letter: letter,
        name: kind == DutyKind.unknown ? letter : DutyWidgetData._nameOf(kind),
        kind: kind,
      ),
    );
  }

  final DateTime from;
  final DateTime to;
  final List<(DateTime, DutyType)> strip;

  /// More days off than this are cut short in the middle.
  static const _most = 7;

  /// [strip] as it fits in one line, with null for what is left out.
  List<(DateTime, DutyType)?> get shown {
    final before = strip.where((duty) => duty.$1.isBefore(from));
    final after = strip.where((duty) => duty.$1.isAfter(to));
    final off = strip
        .where((duty) => !duty.$1.isBefore(from) && !duty.$1.isAfter(to))
        .toList();
    return [
      ...before,
      if (off.length <= _most)
        ...off
      else ...[
        ...off.take(4),
        null,
        ...off.skip(off.length - 2),
      ],
      ...after,
    ];
  }

  @override
  String get beside {
    if (!isOfToday) return DutyWords.span(from, to, withMonth: true);
    final days = from.difference(today!).inDays;
    return switch (days) {
      <= 0 => '지금',
      1 => '내일부터',
      _ => '$days일 뒤',
    };
  }

  @override
  String? get spokenBeside => beside;

  String get spoken => [
    for (final (day, type) in strip)
      if (day.isBefore(from)) '${day.day}일 ${type.name}',
    '${DutyWords.span(from, to)} 쉬는 날',
    for (final (day, type) in strip)
      if (day.isAfter(to)) '${day.day}일 ${type.name}',
  ].join(', ');
}

/// A month with the days of one duty filled in: those behind faintly, those
/// to come as the calendar does.
class DutyMonthView extends StatelessWidget {
  const DutyMonthView(this.data, {super.key});

  final DutyMonthData data;

  @override
  Widget build(BuildContext context) {
    final scale = _scaleOf(context);
    final colors = AssistantColors.of(context);
    final duty = DutyColors.of(context);
    final lead = data.month.weekday % 7;
    final count = DutyRoster.daysIn(data.month);
    final finished = {for (final day in data.finished) day.day};
    final left = {for (final day in data.left) day.day};
    final today = switch (data.today) {
      final today? when data.isOfToday && today.month == data.month.month =>
        today.day,
      _ => null,
    };

    Set<int>? groupOf(int day) => left.contains(day)
        ? left
        : finished.contains(day)
        ? finished
        : null;

    Widget cell(int column, int day) {
      final group = groupOf(day);
      return _MonthDay(
        day: day,
        kind: data.kind,
        scale: scale,
        isLeft: identical(group, left),
        isMarked: group != null,
        // Days in a row are one, as on the calendar.
        joinsBefore: column > 0 && group != null && group.contains(day - 1),
        joinsAfter: column < 6 && group != null && group.contains(day + 1),
        isToday: day == today,
      );
    }

    return Semantics(
      label: data.spoken,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(
                  child: Text(
                    _weekday(column),
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.linear(scale),
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      color: switch (column) {
                        0 => duty.sunday,
                        6 => duty.saturday,
                        _ => colors.muted,
                      },
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var first = 1 - lead; first <= count; first += 7)
            Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: switch (first + column) {
                      final day when day >= 1 && day <= count => cell(
                        column,
                        day,
                      ),
                      _ => const SizedBox.shrink(),
                    },
                  ),
              ],
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              if (finished.isNotEmpty)
                _Legend(
                  kind: data.kind,
                  isLeft: false,
                  label: data.finishedLabel,
                ),
              if (left.isNotEmpty)
                _Legend(kind: data.kind, isLeft: true, label: data.leftLabel),
            ],
          ),
        ],
      ),
    );
  }
}

/// The letters in a cell grow with the text only as far as seven columns
/// leave room.
double _scaleOf(BuildContext context) =>
    (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(1, 1.4).toDouble();

/// From Sunday, as the calendar.
String _weekday(int column) =>
    AppUtils.weekDay2Text(column == 0 ? DateTime.sunday : column);

/// The fill of a day of [kind], or of one that is over.
BoxDecoration _fill(
  BuildContext context,
  DutyKind kind, {
  required bool isLeft,
  required BorderRadius radius,
}) {
  final tone = DutyColors.of(context).toneOf(kind);
  final faint = AssistantColors.of(context).dark ? .2 : .11;
  return BoxDecoration(
    color: isLeft ? null : tone.chart.withValues(alpha: faint),
    gradient: isLeft ? tone.fill : null,
    borderRadius: radius,
  );
}

class _MonthDay extends StatelessWidget {
  const _MonthDay({
    required this.day,
    required this.kind,
    required this.scale,
    required this.isMarked,
    required this.isLeft,
    required this.joinsBefore,
    required this.joinsAfter,
    required this.isToday,
  });

  final int day;
  final DutyKind kind;
  final double scale;
  final bool isMarked;
  final bool isLeft;
  final bool joinsBefore;
  final bool joinsAfter;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final ink = isLeft
        ? DutyColors.of(context).toneOf(kind).ink
        : isMarked || isToday
        ? colors.text
        : colors.secondary;
    final height = 28 * scale;
    const round = Radius.circular(10);
    return SizedBox(
      height: height + 6,
      child: Center(
        child: Container(
          height: height,
          margin: EdgeInsets.only(
            left: joinsBefore ? 0 : 3,
            right: joinsAfter ? 0 : 3,
          ),
          decoration: isMarked
              ? _fill(
                  context,
                  kind,
                  isLeft: isLeft,
                  radius: BorderRadius.horizontal(
                    left: joinsBefore ? Radius.zero : round,
                    right: joinsAfter ? Radius.zero : round,
                  ),
                )
              : null,
          alignment: Alignment.center,
          child: Container(
            width: height - 4,
            height: height - 4,
            alignment: Alignment.center,
            decoration: isToday
                ? BoxDecoration(
                    border: Border.all(color: ink, width: 1.5),
                    shape: BoxShape.circle,
                  )
                : null,
            child: Text(
              '$day',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: TextScaler.linear(scale),
              style: TextStyle(
                fontSize: 13,
                height: 1.2,
                fontWeight: isLeft
                    ? FontWeight.w800
                    : isMarked || isToday
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.kind,
    required this.isLeft,
    required this.label,
  });

  final DutyKind kind;
  final bool isLeft;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 12,
        height: 12,
        decoration: _fill(
          context,
          kind,
          isLeft: isLeft,
          radius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: TextStyle(
          fontSize: 12,
          height: 1.5,
          color: AssistantColors.of(context).secondary,
        ),
      ),
    ],
  );
}

/// The days off in a line, and the way to them on the calendar.
class DaysOffView extends StatelessWidget {
  const DaysOffView(this.data, {super.key, required this.onOpen});

  final DaysOffData data;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final shown = data.shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: data.spoken,
          excludeSemantics: true,
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 4.0;
              final room = constraints.maxWidth - gap * (shown.length - 1);
              final size = math.min<double>(40, room / shown.length);
              return Row(
                spacing: gap,
                children: [
                  for (final duty in shown)
                    SizedBox(
                      width: size,
                      child: duty == null
                          ? const _LeftOut()
                          : _StripDay(day: duty.$1, type: duty.$2, size: size),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: 16),
        CardButton(
          label: '달력에서 보기',
          icon: Icons.calendar_today_rounded,
          onPressed: () => onOpen(data.from),
        ),
      ],
    );
  }
}

class _StripDay extends StatelessWidget {
  const _StripDay({required this.day, required this.type, required this.size});

  final DateTime day;
  final DutyType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = AssistantColors.of(context);
    final duty = DutyColors.of(context);
    final scale = _scaleOf(context);
    return Column(
      children: [
        Text(
          AppUtils.weekDay2Text(day.weekday),
          textScaler: TextScaler.linear(scale),
          style: TextStyle(
            fontSize: 11,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: switch (day.weekday) {
              DateTime.sunday => duty.sunday,
              DateTime.saturday => duty.saturday,
              _ => colors.muted,
            },
          ),
        ),
        const SizedBox(height: 4),
        DutyTile(type, size: size),
        const SizedBox(height: 4),
        Text(
          '${day.day}',
          textScaler: TextScaler.linear(scale),
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: colors.secondary,
          ),
        ),
      ],
    );
  }
}

class _LeftOut extends StatelessWidget {
  const _LeftOut();

  @override
  Widget build(BuildContext context) => Center(
    child: Icon(
      Icons.more_horiz_rounded,
      size: 18,
      color: AssistantColors.of(context).muted,
    ),
  );
}
