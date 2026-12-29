import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/d_day_count.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How far it is to the day somebody counts down to, under their calendar. A
/// bar for each day at work until then says it at a glance.
class DDayCard extends StatefulWidget {
  const DDayCard({super.key, required this.onDay, this.month});

  final ValueChanged<DateTime> onDay;

  /// The month it goes with, where each has its own page.
  final DateTime? month;

  @override
  State<DDayCard> createState() => _DDayCardState();
}

class _DDayCardState extends State<DDayCard> {
  final _space = Get.find<DutySpaceController>();

  /// For what is to be sent in before the day comes.
  final _months = MonthsInUse();

  @override
  void dispose() {
    _months.close();
    super.dispose();
  }

  static int _months0(DateTime day) => day.year * 12 + day.month;

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(() {
      final isOn = decor.isOn.value;
      if (!decor.isOffered ||
          !isOn &&
              decor.isNurse &&
              (_space.isPainting.value || friendBesideMe() != null)) {
        return const SizedBox.shrink();
      }
      final dDay = decor.dDay;
      // Pages turn over each other, and only one can have it.
      final key = widget.month == null ? decor.countKey : null;
      if (dDay == null) {
        return isOn && decor.tool.value == DecorTool.dDay
            ? _EmptyCard(key: key)
            : const SizedBox.shrink();
      }
      // In the months on the way there.
      final month = _months0(widget.month ?? decor.month);
      if (month < _months0(decor.today) || month > _months0(dDay.date)) {
        return const SizedBox.shrink();
      }
      return _Card(
        key: key,
        dDay: dDay,
        count: decor.countOf(dDay, months: _months),
        photo: decor.isShown ? dDay.picture?.day : null,
        duty: decor.isNurse
            ? Get.find<DutyStore>().roster.value.typeOn(dDay.date)
            : null,
        onTap: () =>
            isOn ? decor.take(DecorTool.dDay) : widget.onDay(dDay.date),
      );
    });
  }
}

const _margin = EdgeInsets.fromLTRB(16, 14, 16, 0);
const _radius = BorderRadius.all(Radius.circular(22));

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.dDay,
    required this.count,
    required this.photo,
    required this.duty,
    required this.onTap,
  });

  final DDay dDay;
  final DDayCount count;

  /// What goes beside it, where decorations are shown.
  final ui.Image? photo;

  /// What the roster has on the day itself.
  final DutyType? duty;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = DecorController.nameOf(dDay);
    final DDayCount(:headline, :note) = count;
    final isStacked = stacksForText(context);
    final title = TextStyle(
      color: colors.text,
      fontSize: 16,
      fontWeight: FontWeight.w800,
      letterSpacing: -.3,
      height: 1.35,
    );
    final aside = Text(
      note,
      style: TextStyle(
        color: colors.secondaryText,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.4,
      ),
    );
    return Semantics(
      button: true,
      label: [
        '디데이',
        '$name$headline',
        note,
        DutyWords.date(dDay.date),
        if (duty case final duty?) '그날은 ${duty.name}',
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: _margin,
        child: Material(
          color: CalendarPaper.isUnder(context)
              ? colors.surface.withValues(alpha: .8)
              : colors.subtleSurface,
          shape: RoundedRectangleBorder(
            borderRadius: _radius,
            side: BorderSide(color: colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: _BesidePhoto(
              photo,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isStacked) ...[
                    Text(AppUtils.keepWords('$name$headline'), style: title),
                    const SizedBox(height: 2),
                    aside,
                  ] else
                    Row(
                      spacing: 10,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              // The name gives way, the count never does.
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: title,
                                ),
                              ),
                              Text(headline, style: title),
                            ],
                          ),
                        ),
                        aside,
                      ],
                    ),
                  if (count.showsSteps) ...[
                    const SizedBox(height: 9),
                    _Steps(count.steps),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What the card says, to the right of the photo if there is one.
class _BesidePhoto extends StatelessWidget {
  const _BesidePhoto(this.photo, {required this.child});

  final ui.Image? photo;
  final Widget child;

  static const _side = 56.0;

  @override
  Widget build(BuildContext context) => switch (photo) {
    null => Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      child: child,
    ),
    final photo => Padding(
      padding: const EdgeInsets.fromLTRB(9, 9, 16, 9),
      child: Row(
        spacing: 13,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: OwnImage(
              photo,
              width: _side,
              height: _side,
              fit: BoxFit.cover,
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  };
}

/// One mark for each day until then, and a ring for the day itself.
class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<DDayStep> steps;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 12,
    child: Row(
      spacing: 3,
      children: [
        for (final step in steps) Expanded(child: _Step(step)),
        Container(
          width: 12,
          margin: const EdgeInsets.only(left: 2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: context.colors.text, width: 3.5),
          ),
        ),
      ],
    ),
  );
}

class _Step extends StatelessWidget {
  const _Step(this.step);

  final DDayStep step;

  static const _bar = 10.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget bar(Widget child) => Center(
      child: SizedBox(height: _bar, child: child),
    );
    Widget shift({double opacity = 1}) {
      final tone = duty.toneOf(step.duty!);
      return bar(
        DecoratedBox(
          decoration: BoxDecoration(
            // The fills of the dark are too deep for so thin a line.
            color: isDark ? tone.chart.withValues(alpha: opacity) : null,
            gradient: isDark
                ? null
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      tone.top.withValues(alpha: opacity),
                      tone.bottom.withValues(alpha: opacity),
                    ],
                  ),
            border: isDark
                ? null
                : Border.all(
                    color: tone.ink.withValues(alpha: .22 * opacity),
                    width: .5,
                  ),
            borderRadius: BorderRadius.circular(_bar / 2),
          ),
          child: const SizedBox.expand(),
        ),
      );
    }

    Widget dot({Color? color, Color? line}) => Center(
      child: Container(
        width: 5,
        height: 5,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: line == null ? null : Border.all(color: line, width: 1.2),
        ),
      ),
    );

    return switch (step.kind) {
      DDayStepKind.worked => shift(opacity: .34),
      DDayStepKind.work => shift(),
      DDayStepKind.standby => bar(
        ClipRRect(
          borderRadius: BorderRadius.circular(_bar / 2),
          child: CustomPaint(
            painter: HatchPainter(
              base: duty.education.top,
              line: duty.education.chart,
              width: 2,
              step: 6,
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
      DDayStepKind.off => dot(color: duty.off.ink.withValues(alpha: .52)),
      DDayStepKind.unknown => dot(line: colors.muted.withValues(alpha: .7)),
      DDayStepKind.deadline => bar(
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.accent,
            borderRadius: BorderRadius.circular(_bar / 2),
          ),
          child: const SizedBox.expand(),
        ),
      ),
      DDayStepKind.nothing => dot(color: colors.muted.withValues(alpha: .5)),
    };
  }
}

/// Where the card is going to be.
class _EmptyCard extends StatelessWidget {
  const _EmptyCard({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: _margin,
    child: CustomPaint(
      painter: DashedOutlinePainter(
        color: context.colors.muted.withValues(alpha: .6),
        radius: 22,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        alignment: Alignment.center,
        child: Text(
          '달력에서 셀 날을 눌러요',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.secondaryText,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
      ),
    ),
  );
}
