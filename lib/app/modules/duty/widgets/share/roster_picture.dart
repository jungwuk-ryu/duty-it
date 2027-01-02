import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/decorated_month.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_head.dart';
import 'package:duty_it/app/modules/duty/widgets/share/picture_sheet.dart';
import 'package:flutter/material.dart';

/// A month of the roster as a picture for others. It has the duties with their
/// hours, which not everybody knows by their letters, and nothing else of the
/// days.
class RosterPicture extends StatelessWidget {
  const RosterPicture({
    super.key,
    required this.month,
    required this.roster,
    this.name,
    this.decor,
  });

  final DateTime month;
  final DutyRoster roster;

  /// Whose it is, where that is known.
  final String? name;

  /// What lies on the calendar, or null to leave it out.
  final Decor? decor;

  static const _side = 18.0;

  /// The duties alone of [month] in [roster], of the days [from] on. What else
  /// there is to them, such as a wish or a note, is nobody else's.
  static DutyRoster duties(
    DutyRoster roster,
    DateTime month, {
    DateTime? from,
  }) => DutyRoster(
    types: roster.types,
    days: {
      for (final day in DutyRoster.daysOf(month))
        if (from == null || !day.isBefore(from))
          if (roster.dayOf(day).typeId case final type?)
            day: DutyDay(typeId: type),
    },
  );

  @override
  Widget build(BuildContext context) {
    final decor = this.decor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final look = decor == null
        ? null
        : PaperLook.of(decor, month: month, isDark: isDark);
    return PictureSheet(
      theme: look?.theme,
      ground: look == null ? null : PaperFill(look, moves: false),
      child: Builder(
        builder: (context) => Padding(
          padding: EdgeInsets.fromLTRB(
            _side,
            24,
            _side,
            look?.hasGround ?? false
                ? 16 +
                      CalendarPaper.groundHeight(
                        context,
                        look,
                        PictureSheet.width,
                      )
                : 24,
          ),
          child: _page(context, isNight: look?.inks.isNight),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, {required bool? isNight}) {
    final onPaper = switch (decor) {
      final decor? => MonthDecor(decor, month),
      null => null,
    };
    final title = decor?.titleOf(month);
    final metrics = DutyGridMetrics.of(context, lines: 0, month: month);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PictureHead('${name == null ? '' : '$name의 '}${month.month}월 근무'),
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TapeStrip.title(
                pattern: title.pattern,
                text: title.text,
                height: 35,
                fontSize: 16,
                isNight: isNight,
              ),
            ),
          ),
        const SizedBox(height: 14),
        const DutyWeekdays(),
        const SizedBox(height: 2),
        DecoratedMonth(
          month: month,
          metrics: metrics,
          decor: onPaper,
          readRoster: () => roster,
          readChips: () => const [],
          child: DutyMonthGrid(
            month: month,
            metrics: metrics,
            roster: roster,
            // Whoever gets it looks at it on another day.
            today: DateTime.utc(0),
            chips: const [],
            entriesOn: (_) => const [],
            onDay: (_) {},
            // As with the days of others, short rests are left out.
            sharedOff: const {},
            decor: onPaper,
            marksGaps: false,
          ),
        ),
        const SizedBox(height: 12),
        _hours(context),
      ],
    );
  }

  /// What the letters stand for, from the earliest duty to the days off.
  Widget _hours(BuildContext context) {
    final colors = context.colors;
    final ids = {for (final day in roster.days.values) ?day.typeId};
    final types =
        [for (final id in ids) roster.types[id] ?? DutyType.unknown(id)]..sort(
          (a, b) =>
              (a.startMinute ?? 1 << 20).compareTo(b.startMinute ?? 1 << 20),
        );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 14,
      runSpacing: 8,
      children: [
        for (final type in types)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              DutyTile(type, size: 22),
              Text(
                [type.name, ?DutyWords.hours(type)].join(' '),
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.2,
                ),
              ),
            ],
          ),
      ],
    );
  }
}
