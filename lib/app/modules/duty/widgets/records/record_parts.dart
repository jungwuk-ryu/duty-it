import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// A part of the records: what it is about, with the sum of it aside, and a
/// card.
class RecordSection extends StatelessWidget {
  const RecordSection({
    super.key,
    required this.title,
    required this.children,
    this.aside,
    this.onAside,
    this.trailing,
    this.padding = const EdgeInsets.all(18),
  });

  final String title;
  final String? aside;

  /// Changes what [aside] says.
  final VoidCallback? onAside;

  /// Stands in for [aside].
  final Widget? trailing;

  /// Around what is on the card.
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RecordHeading(
        title: title,
        aside: aside,
        onAside: onAside,
        trailing: trailing,
      ),
      DutyCardFrame(
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );
}

/// What stands over a card, with a few words or a control aside.
class RecordHeading extends StatelessWidget {
  const RecordHeading({
    super.key,
    required this.title,
    this.aside,
    this.onAside,
    this.trailing,
  });

  final String title;
  final String? aside;
  final VoidCallback? onAside;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final aside = this.aside;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: TextStyle(
                color: colors.text,
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -.4,
                height: 1.4,
              ),
            ),
          ),
          if (trailing case final trailing?)
            trailing
          else if (aside != null && onAside != null)
            AsideButton(label: aside, onTap: onAside!)
          else if (aside != null)
            Text(
              aside,
              style: TextStyle(
                color: colors.muted,
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
        ],
      ),
    );
  }
}

/// Something to do about what stands beside it.
class AsideButton extends StatelessWidget {
  const AsideButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: context.colors.secondaryText,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: context.colors.muted,
            ),
          ],
        ),
      ),
    ),
  );
}

/// What a card comes to, in a sentence, with a quieter line under it.
class RecordHeadline extends StatelessWidget {
  const RecordHeadline(this.text, {super.key, this.note});

  final String text;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        AppUtils.keepWords(text),
        semanticsLabel: text,
        style: TextStyle(
          color: context.colors.text,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: -.3,
          height: 1.45,
        ),
      ),
      if (note case final note?) RecordNote(note, top: 2),
    ],
  );
}

/// A line that explains.
class RecordNote extends StatelessWidget {
  const RecordNote(this.text, {super.key, this.top = 10});

  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top),
    child: Text(
      AppUtils.keepWords(text),
      semanticsLabel: text,
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.55),
    ),
  );
}

class RecordDivider extends StatelessWidget {
  const RecordDivider({super.key, this.space = 14});

  final double space;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: space),
    child: Divider(height: 1, thickness: 1, color: context.colors.border),
  );
}

/// How a fact stands: as it should be, short of it, or neither.
enum FactTone { plain, good, short }

/// One thing the roster tells, with its value at the end of the line.
class RecordFact extends StatelessWidget {
  const RecordFact({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.tone = FactTone.plain,
    this.isLast = false,
  });

  final String label;
  final String value;

  /// Those that are good or short have their own.
  final IconData? icon;
  final FactTone tone;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final (icon, color) = switch (tone) {
      FactTone.plain => (this.icon, colors.icon),
      FactTone.good => (Icons.check_rounded, duty.ok),
      FactTone.short => (Icons.bolt_rounded, duty.warnSurfaceInk),
    };
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : Border(bottom: BorderSide(color: colors.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 19, color: color),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(value),
                    semanticsLabel: value,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 14,
                      height: 1.55,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A number that stands for itself, with what it is below it.
class RecordFigure {
  const RecordFigure({
    required this.value,
    required this.label,
    this.note,
    this.icon,
    this.onTap,
    this.spoken,
  });

  final String value;
  final String label;
  final String? note;

  /// Beside the value, on one that can be tapped.
  final IconData? icon;
  final VoidCallback? onTap;

  /// What a screen reader says, where the value is covered.
  final String? spoken;
}

/// Numbers side by side, or one below the other where the text is large.
class RecordFigures extends StatelessWidget {
  const RecordFigures(this.figures, {super.key});

  final List<RecordFigure> figures;

  @override
  Widget build(BuildContext context) {
    final tiles = [for (final figure in figures) _FigureTile(figure)];
    if (stacksForText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: tiles,
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [for (final tile in tiles) Expanded(child: tile)],
      ),
    );
  }
}

class _FigureTile extends StatelessWidget {
  const _FigureTile(this.figure);

  final RecordFigure figure;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final shape = BorderRadius.circular(14);
    return MergeSemantics(
      child: Semantics(
        button: figure.onTap != null,
        label: figure.spoken,
        excludeSemantics: figure.spoken != null,
        onTap: figure.spoken == null ? null : figure.onTap,
        child: Material(
          color: colors.mutedSurface,
          borderRadius: shape,
          child: InkWell(
            onTap: figure.onTap,
            borderRadius: shape,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(11, 11, 8, 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(
                      spacing: 5,
                      children: [
                        Text(
                          figure.value,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.4,
                            height: 1.35,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        if (figure.icon case final icon?)
                          Icon(icon, size: 16, color: colors.muted),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    AppUtils.keepWords(figure.label),
                    semanticsLabel: figure.label,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                    ),
                  ),
                  if (figure.note case final note?)
                    Text(
                      AppUtils.keepWords(note),
                      semanticsLabel: note,
                      style: TextStyle(
                        color: colors.muted,
                        fontSize: 12,
                        height: 1.45,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How something is counted, with the way to change it.
class RecordBasis extends StatelessWidget {
  const RecordBasis({
    super.key,
    required this.text,
    required this.action,
    required this.onTap,
    this.note,
  });

  final String text;
  final String? note;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      spacing: 12,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: colors.secondaryText,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.45,
                ),
              ),
              if (note case final note?)
                Text(
                  AppUtils.keepWords(note),
                  semanticsLabel: note,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
            ],
          ),
        ),
        RecordButton(label: action, onTap: onTap),
      ],
    );
  }
}

/// A button at the end of a line on a card.
class RecordButton extends StatelessWidget {
  const RecordButton({
    super.key,
    required this.label,
    required this.onTap,
    this.spoken,
  });

  final String label;

  /// Said in place of the [label], where that leaves open what it is about.
  final String? spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        backgroundColor: colors.surface,
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Text(label, semanticsLabel: spoken),
    );
  }
}

/// A row that opens something more.
class RecordLink extends StatelessWidget {
  const RecordLink({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.note,
    required this.onTap,
    this.needsCare = false,
  }) : assert(icon != null || leading != null, 'It begins with a picture');

  final IconData? icon;

  /// Stands in the place of the [icon].
  final Widget? leading;
  final String title;
  final String? note;
  final VoidCallback onTap;

  /// Whether the [note] tells of something to see to.
  final bool needsCare;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                leading ?? IconTile(icon!),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                      if (note case final note?)
                        Text(
                          AppUtils.keepWords(note),
                          semanticsLabel: note,
                          style: TextStyle(
                            color: needsCare
                                ? DutyColors.of(context).warnSurfaceInk
                                : colors.muted,
                            fontSize: 13,
                            fontWeight: needsCare ? FontWeight.w600 : null,
                            height: 1.45,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A bar from the left, and a line where the [usual] number is.
class RecordBar extends StatelessWidget {
  const RecordBar({
    super.key,
    required this.share,
    this.usual,
    required this.color,
    this.thickness = 11,
  });

  /// How far the line of the usual number stands out on both sides.
  static const _overhang = 4.0;

  /// How much of the room it takes, from 0 to 1.
  final double share;
  final double? usual;
  final Color color;
  final double thickness;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: share),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
    builder: (context, share, _) => CustomPaint(
      size: Size(double.infinity, thickness + 2 * _overhang),
      painter: _RecordBarPainter(
        share: share,
        usual: usual,
        color: color,
        line: context.colors.text,
        surface: context.colors.subtleSurface,
      ),
    ),
  );
}

class _RecordBarPainter extends CustomPainter {
  const _RecordBarPainter({
    required this.share,
    required this.usual,
    required this.color,
    required this.line,
    required this.surface,
  });

  final double share;
  final double? usual;
  final Color color;
  final Color line;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    // Room for the line at the very end.
    final width = usual == null ? size.width : size.width - 4;
    const top = RecordBar._overhang;
    final bottom = size.height - RecordBar._overhang;
    if (share > 0) {
      canvas.drawRRect(
        RRect.fromLTRBAndCorners(
          0,
          top,
          math.max(3, share * width),
          bottom,
          topRight: const Radius.circular(4),
          bottomRight: const Radius.circular(4),
        ),
        Paint()..color = color,
      );
    }
    if (usual case final usual?) {
      final x = usual * width;
      // Set off from the bar it crosses.
      canvas.drawRect(
        Rect.fromLTRB(x - 3, top, x + 3, bottom),
        Paint()..color = surface,
      );
      canvas.drawRRect(
        RRect.fromLTRBR(x - 1, 0, x + 1, size.height, const Radius.circular(1)),
        Paint()..color = line,
      );
    }
  }

  @override
  bool shouldRepaint(_RecordBarPainter oldDelegate) =>
      share != oldDelegate.share ||
      usual != oldDelegate.usual ||
      color != oldDelegate.color ||
      line != oldDelegate.line ||
      surface != oldDelegate.surface;
}
