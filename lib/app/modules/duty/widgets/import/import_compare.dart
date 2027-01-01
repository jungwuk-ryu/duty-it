import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:flutter/material.dart';

/// A month with every day as it is on the picture, and right under that what it
/// was read as, so that one look over the page finds what is wrong.
class ImportCompare extends StatelessWidget {
  const ImportCompare({
    super.key,
    required this.controller,
    required this.import,
    required this.month,
    required this.preview,
    required this.selectedDay,
    required this.onDay,
  });

  final DutyImportController controller;
  final DutyImport import;

  /// One that was read from a picture.
  final ImportMonth month;

  final DutyPreview preview;
  final int? selectedDay;
  final ValueChanged<int> onDay;

  @override
  Widget build(BuildContext context) {
    final lead = month.month.weekday % 7;
    final weeks = dutyWeeksOf(month.month).length;
    return Column(
      children: [
        for (var week = 0; week < weeks; week++)
          Row(
            children: [
              for (var column = 0; column < 7; column++)
                Expanded(
                  child: switch (week * 7 + column - lead + 1) {
                    final day when day > 0 && day <= month.length => _Day(
                      compare: this,
                      day: day,
                      column: column,
                    ),
                    _ => const SizedBox.shrink(),
                  },
                ),
            ],
          ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.compare, required this.day, required this.column});

  final ImportCompare compare;
  final int day;
  final int column;

  @override
  Widget build(BuildContext context) {
    final ImportCompare(:controller, :import, :month) = compare;
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final scale = DutyGridMetrics.scaleOf(context);
    final type = controller.roster.types[import.dutyOn(month, day)];
    final date = month.dateOf(day);
    final isOpen = compare.preview.openDays.contains(date);
    final before = compare.preview.before[date];
    final isSelected = compare.selectedDay == day;
    return Semantics(
      button: true,
      selected: isSelected,
      label: [
        DutyWords.dateWithWeekday(date),
        type?.name ?? (_isHidden ? '사진에 안 나온 날' : '근무 없음'),
        if (isOpen) '확인 필요',
        if (before != null) '지금은 ${before.name}',
      ].join(', '),
      excludeSemantics: true,
      onTap: () => compare.onDay(day),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => compare.onDay(day),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '$day',
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: switch (column) {
                    0 => duty.sunday,
                    6 => duty.saturday,
                    _ => colors.text,
                  },
                  fontSize: 12 * scale,
                  fontWeight: FontWeight.w600,
                  height: 1.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    foregroundDecoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_radius),
                      border: isSelected
                          ? Border.all(color: colors.text, width: 2)
                          : isOpen
                          ? Border.all(color: duty.warn, width: 2)
                          : Border.all(color: colors.border),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(_radius),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 30 * scale,
                            child: _isHidden
                                ? ColoredBox(color: colors.surface)
                                : _original,
                          ),
                          SizedBox(
                            height: 26 * scale,
                            child: _Read(type, isOpen: isOpen, scale: scale),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (before != null && !isOpen)
                    Positioned(
                      top: -3,
                      right: -2,
                      child: DutyChangeDot(size: 9 * scale),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _radius = 9.0;

  /// Whether the picture ends before this day.
  bool get _isHidden => compare.month.reading!.days[day - 1].isHidden;

  /// The mark of the day, or its whole cell where there is none.
  Widget get _original {
    final month = compare.month;
    final CaptureReading(:days, :marks, :ground) = month.reading!;
    final CaptureDay(:cell, :mark, :box) = days[day - 1];
    final isTinted = mark != null && marks[mark].look.kind == MarkKind.tint;
    return CapturePiece(
      image: compare.controller.imageOf(month),
      box: isTinted ? cell.box : box ?? cell.box,
      ground: ground,
      margin: box == null || isTinted ? 0 : 3,
      radius: 0,
      isFramed: false,
    );
  }
}

/// What a day was read as, in the colour it has in the calendar.
class _Read extends StatelessWidget {
  const _Read(this.type, {required this.isOpen, required this.scale});

  final DutyType? type;
  final bool isOpen;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (type case final type?) {
      return DutyFill(
        kind: type.kind,
        radius: 0,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: DutyLetterText(type, size: 15 * scale),
          ),
        ),
      );
    }
    final duty = DutyColors.of(context);
    return ColoredBox(
      color: isOpen ? duty.warnSurface : context.colors.surface,
      child: Center(
        child: Text(
          isOpen ? '?' : '–',
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            color: isOpen ? duty.warnSurfaceInk : context.colors.muted,
            fontSize: 15 * scale,
            fontWeight: FontWeight.w800,
            height: 1.2,
          ),
        ),
      ),
    );
  }
}
