import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/d_day_count.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/d_day_photo_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/months_in_use.dart';
import 'package:duty_it/app/modules/decor/widgets/beside_d_day.dart';
import 'package:duty_it/app/modules/decor/widgets/calendar_paper.dart';
import 'package:duty_it/app/modules/decor/widgets/d_day_sheet.dart';
import 'package:duty_it/app/modules/decor/widgets/decor_sight.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/beside_me.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// How far it is to the day somebody counts down to, under their calendar. A
/// bar for each day at work until then says it at a glance. Held, it opens what
/// can be changed about it.
class DDayCard extends StatefulWidget {
  const DDayCard({
    super.key,
    required ValueChanged<DateTime> this.onDay,
    this.month,
  }) : isBeside = false;

  /// Beside the calendar of a wide window, whatever month that is on. It fills
  /// the height it is given, with the photo as large as that lets it be.
  const DDayCard.beside({super.key, required ValueChanged<DateTime> this.onDay})
    : month = null,
      isBeside = true;

  /// To look at while it is changed.
  const DDayCard.preview({super.key})
    : month = null,
      onDay = null,
      isBeside = true;

  final bool isBeside;
  final ValueChanged<DateTime>? onDay;

  /// The month it goes with, where each has its own page.
  final DateTime? month;

  @override
  State<DDayCard> createState() => _DDayCardState();
}

class _DDayCardState extends State<DDayCard> {
  final _space = Get.find<DutySpaceController>();

  /// For what is to be sent in before the day comes.
  final _months = MonthsInUse();

  /// The item that stood there when the card was last built.
  ({String? id})? _stood;

  @override
  void dispose() {
    _months.close();
    super.dispose();
  }

  static int _months0(DateTime day) => day.year * 12 + day.month;

  /// What stands there, where decorations are shown.
  BesideDDay? _beside(DecorController decor, DDay dDay) {
    final photo = DDayPhotoController.instance;
    if (photo.isAdding.value || dDay.picture != null) {
      return PhotoBeside(
        dDay.picture?.image,
        isAdding: photo.isAdding.value,
        picked: photo.picked.value,
      );
    }
    final item = decor.dDayItem;
    final stood = _stood;
    _stood = (id: item?.id);
    return item == null
        ? null
        : ItemBeside(
            item,
            decor.poseOn(dDay.date, months: _months),
            lands: stood != null && stood.id != item.id,
          );
  }

  void _open() {
    HapticFeedback.mediumImpact();
    // A sheet is not written on the paper of the calendar.
    DDaySheet.show(Navigator.of(context).context).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return const SizedBox.shrink();
    return Obx(() {
      final isOn = decor.isOn.value;
      final isBeside = widget.isBeside;
      final onDay = widget.onDay;
      if (!decor.isOffered ||
          !isBeside &&
              !isOn &&
              decor.isNurse &&
              (_space.isPainting.value || friendBesideMe() != null)) {
        return const SizedBox.shrink();
      }
      final dDay = decor.dDay;
      // Months turn over each other, and only one can have it. In a wide
      // window there may be another in the tray.
      final key = widget.month == null && !isBeside
          ? DecorSight.around(context)?.countKey
          : null;
      if (dDay == null) {
        return isOn && decor.tool.value == DecorTool.dDay
            ? _EmptyCard(key: key, isBeside: isBeside)
            : const SizedBox.shrink();
      }
      // In the months on the way there.
      final month = _months0(widget.month ?? decor.month);
      if (!isBeside &&
          (month < _months0(decor.today) || month > _months0(dDay.date))) {
        return const SizedBox.shrink();
      }
      return _Card(
        key: key,
        isBeside: isBeside,
        dDay: dDay,
        count: decor.countOf(dDay, months: _months),
        beside:
            onDay == null || decor.isShown || isBeside && !decor.isClean.value
            ? _beside(decor, dDay)
            : null,
        duty: decor.isNurse
            ? Get.find<DutyStore>().roster.value.typeOn(dDay.date)
            : null,
        onTap: onDay == null
            ? null
            : () => isOn ? decor.take(DecorTool.dDay) : onDay(dDay.date),
        // The tray has all of it already.
        onHold: onDay == null
            ? null
            : isOn
            ? () => decor.take(DecorTool.dDay)
            : _open,
      );
    });
  }
}

const _margin = EdgeInsets.fromLTRB(16, 14, 16, 0);
const _radius = 22.0;
const _tallRadius = 30.0;

class _Card extends StatelessWidget {
  const _Card({
    super.key,
    required this.isBeside,
    required this.dDay,
    required this.count,
    required this.beside,
    required this.duty,
    required this.onTap,
    required this.onHold,
  });

  final bool isBeside;
  final DDay dDay;
  final DDayCount count;

  final BesideDDay? beside;

  /// What the roster has on the day itself.
  final DutyType? duty;
  final VoidCallback? onTap;
  final VoidCallback? onHold;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = DecorController.nameOf(dDay);
    Widget card({double radius = _radius, required Widget child}) => Material(
      color: CalendarPaper.isUnder(context)
          ? colors.surface.withValues(alpha: .8)
          : colors.subtleSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, onLongPress: onHold, child: child),
    );
    return Semantics(
      button: onTap != null,
      label: [
        '디데이',
        '$name${count.headline}',
        count.note,
        DutyWords.date(dDay.date),
        if (duty case final duty?) '그날은 ${duty.name}',
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      onLongPress: onHold,
      onLongPressHint: onHold == null ? null : '디데이 고치기',
      child: !isBeside
          ? Padding(
              padding: _margin,
              child: card(child: _Line(name, count, beside)),
            )
          : LayoutBuilder(
              builder: (context, constraints) {
                if (!constraints.hasBoundedHeight) {
                  return card(child: _Line(name, count, beside));
                }
                final height = constraints.maxHeight;
                return height < _Tall.least
                    ? card(
                        radius: 27,
                        child: Center(
                          child: _Line(name, count, beside, isLow: true),
                        ),
                      )
                    : card(
                        radius: _tallRadius,
                        child: _Tall(name, count, beside),
                      );
              },
            ),
    );
  }
}

/// The count on one line, over a mark for each day.
class _Line extends StatelessWidget {
  const _Line(this.name, this.count, this.beside, {this.isLow = false});

  final String name;
  final DDayCount count;
  final BesideDDay? beside;

  /// Whether it has to do with the height of a folded card.
  final bool isLow;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final DDayCount(:headline, :note) = count;
    // Beside a folded card there is no room for all of it.
    final isShort =
        isLow && (beside != null || MediaQuery.sizeOf(context).width < 720);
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
    final words = Row(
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
    );
    return _WithPicture(
      beside,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stacksForText(context)) ...[
            Text(AppUtils.keepWords('$name$headline'), style: title),
            const SizedBox(height: 2),
            aside,
          ] else if (isShort) ...[
            words,
            aside,
          ] else
            Row(
              spacing: 10,
              children: [
                Expanded(child: words),
                aside,
              ],
            ),
          if (count.showsSteps && !isShort) ...[
            const SizedBox(height: 9),
            _Steps(count.steps),
          ],
        ],
      ),
    );
  }
}

/// All there is to it, with what stands beside it over the words, or the count
/// as large as the one to the next duty beside it.
class _Tall extends StatelessWidget {
  const _Tall(this.name, this.count, this.beside);

  final String name;
  final DDayCount count;
  final BesideDDay? beside;

  /// Lower than this the one line looks better.
  static const least = 180.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final beside = this.beside;
    // A new line begins with what is counted, not within it.
    final [to, ...what] = count.headline.split(' ');
    Text words(double size) => Text(
      [
        AppUtils.keepWords('$name$to'),
        if (what.isNotEmpty) AppUtils.keepWhole(what.join(' ')),
      ].join(' '),
      maxLines: beside == null ? 3 : 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: colors.text,
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: -size * .035,
        height: 1.26,
      ),
    );
    final note = Text(
      count.note,
      style: TextStyle(
        color: colors.secondaryText,
        fontSize: beside == null ? 14 : 13,
        fontWeight: FontWeight.w700,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.4,
      ),
    );
    final steps = Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _Steps(count.steps),
    );
    return beside == null
        ? Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                note,
                const SizedBox(height: 3),
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: words(30),
                  ),
                ),
                if (count.showsSteps) steps,
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: BesideDDayPicture(beside, radius: 22)),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [words(17), note, if (count.showsSteps) steps],
                  ),
                ),
              ],
            ),
          );
  }
}

/// What the card says, to the right of what stands beside it. That makes its
/// own room, and gives it back.
class _WithPicture extends StatefulWidget {
  const _WithPicture(this.beside, {required this.child});

  final BesideDDay? beside;
  final Widget child;

  @override
  State<_WithPicture> createState() => _WithPictureState();
}

class _WithPictureState extends State<_WithPicture> {
  static const _side = 56.0;
  static const _alone = EdgeInsets.fromLTRB(16, 13, 16, 14);
  static const _with = EdgeInsets.fromLTRB(9, 9, 16, 9);

  /// What stood there last, until its room is gone.
  late BesideDDay? _beside = widget.beside;

  @override
  void didUpdateWidget(_WithPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.beside case final beside?) _beside = beside;
  }

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(end: widget.beside == null ? 0 : 1),
    duration: DuoMotion.durationOf(context),
    curve: Curves.easeOutCubic,
    child: widget.child,
    builder: (context, room, child) => Padding(
      padding: EdgeInsets.lerp(_alone, _with, room)!,
      child: Row(
        children: [
          if (_beside case final beside? when room > 0) ...[
            SizedBox.square(
              dimension: _side * room,
              child: FittedBox(
                child: SizedBox.square(
                  dimension: _side,
                  child: BesideDDayPicture(beside, radius: 15),
                ),
              ),
            ),
            SizedBox(width: 13 * room),
          ],
          Expanded(child: child!),
        ],
      ),
    ),
  );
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
  const _EmptyCard({super.key, required this.isBeside});

  final bool isBeside;

  @override
  Widget build(BuildContext context) => Padding(
    padding: isBeside ? EdgeInsets.zero : _margin,
    child: CustomPaint(
      painter: DashedOutlinePainter(
        color: context.colors.muted.withValues(alpha: .6),
        radius: _radius,
      ),
      child: Container(
        constraints: const BoxConstraints(minHeight: 62),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        alignment: Alignment.center,
        child: Text(
          '달력에서 셀 날 누르기',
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
