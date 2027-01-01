import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/decorated_month.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_month_grid.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_weekdays.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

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

  static const width = 390.0;

  /// The pixels to a point, whatever phone it is made on.
  static const _sharpness = 3.0;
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

  /// What is drawn inside of the [boundary] as a PNG.
  static Future<Uint8List> draw(RenderRepaintBoundary boundary) async {
    final image = await boundary.toImage(pixelRatio: _sharpness);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) {
    final decor = this.decor;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final look = decor == null
        ? null
        : PaperLook.of(decor, month: month, isDark: isDark);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.noScaling,
        devicePixelRatio: _sharpness,
      ),
      child: Theme(
        data: look?.theme ?? Theme.of(context),
        child: SizedBox(
          width: width,
          child: Material(
            type: MaterialType.transparency,
            child: Builder(
              builder: (context) => Stack(
                children: [
                  Positioned.fill(
                    child: look == null
                        ? ColoredBox(color: context.colors.canvas)
                        : PaperFill(look, moves: false),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      _side,
                      24,
                      _side,
                      look?.scene == null
                          ? 24
                          : 16 + PixelSceneView.clearHeight(context, width),
                    ),
                    child: _page(context, isNight: look?.inks.isNight),
                  ),
                ],
              ),
            ),
          ),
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
        _head(context),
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

  Widget _head(BuildContext context) {
    final colors = context.colors;
    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: Text(
            '${name == null ? '' : '$name의 '}${month.month}월 근무',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.text,
              fontSize: 24,
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
              height: 1.3,
            ),
          ),
        ),
        Row(
          spacing: 5,
          children: [
            Image.asset(Assets.icons.logo.path, width: 17, height: 17),
            Text(
              '듀잇',
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -.3,
              ),
            ),
          ],
        ),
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
