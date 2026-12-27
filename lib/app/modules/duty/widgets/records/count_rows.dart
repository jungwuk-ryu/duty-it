import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/record_views.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How many of each duty the month has, against how many there usually are. A
/// row that is tapped names its days.
class CountRows extends StatelessWidget {
  const CountRows({
    super.key,
    required this.summary,
    required this.reference,
    required this.picked,
    required this.onPick,
  });

  final DutyMonthSummary summary;
  final DutyMonthReference? reference;
  final DutyCount? picked;
  final ValueChanged<DutyCount?> onPick;

  @override
  Widget build(BuildContext context) {
    final reference = this.reference;
    // A quiet month keeps short bars.
    final longest = [
      8.0,
      for (final count in DutyCount.values) ...[
        count.of(summary).toDouble(),
        if (reference != null) count.usually(reference),
      ],
    ].reduce(math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final count in DutyCount.values)
          _CountRow(
            count: count,
            value: count.of(summary),
            usual: reference == null ? null : count.usually(reference),
            usualName: reference?.previousMonth == null
                ? '평균'
                : '${reference!.previousMonth!.month}월',
            longest: longest,
            isPicked: picked == count,
            onTap: () {
              HapticFeedback.selectionClick();
              onPick(picked == count ? null : count);
            },
          ),
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.count,
    required this.value,
    required this.usual,
    required this.usualName,
    required this.longest,
    required this.isPicked,
    required this.onTap,
  });

  final DutyCount count;
  final int value;
  final double? usual;
  final String usualName;
  final double longest;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final usual = this.usual;
    final usualText = usual == null
        ? ''
        : '$usualName ${DutyWords.average(usual)}';
    final tile = DutyTile(DutyType.builtInById[count.typeId], size: 28);
    final name = Text(
      count.label,
      style: TextStyle(
        color: colors.text,
        fontSize: 14,
        fontWeight: FontWeight.w600,
        height: 1.4,
      ),
    );
    final bar = _Bar(
      share: value / longest,
      usual: usual == null ? null : usual / longest,
      color: DutyColors.of(context).toneOf(count.kind).chart,
    );
    final number = Text(
      '$value',
      textAlign: TextAlign.end,
      style: TextStyle(
        color: colors.text,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        height: 1.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final aside = Text(
      usualText,
      textAlign: TextAlign.end,
      maxLines: 1,
      style: TextStyle(
        color: colors.muted,
        fontSize: 12,
        height: 1.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return Semantics(
      button: true,
      toggled: isPicked,
      enabled: true,
      label:
          '${count.label} $value${count.unit}'
          '${usual == null ? '' : ', $usualText${count.unit}'}',
      hint: '날짜 보기',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: _Highlight(
          isOn: isPicked,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: stacksForText(context)
                  ? Column(
                      spacing: 6,
                      children: [
                        Row(
                          children: [
                            tile,
                            const SizedBox(width: 9),
                            Expanded(child: name),
                            number,
                            const SizedBox(width: 10),
                            aside,
                          ],
                        ),
                        bar,
                      ],
                    )
                  : Row(
                      children: [
                        tile,
                        const SizedBox(width: 9),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(52),
                          child: name,
                        ),
                        Expanded(child: bar),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(30),
                          child: number,
                        ),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(60),
                          child: aside,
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

/// A shade behind a row, a little wider than what is in it, so that the row
/// lines up with everything else on the card.
class _Highlight extends StatelessWidget {
  const _Highlight({required this.isOn, required this.child});

  static const _overhang = 8.0;

  final bool isOn;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.mutedSurface;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -_overhang,
          right: -_overhang,
          top: 0,
          bottom: 0,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: isOn ? color : color.withValues(alpha: 0),
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// A bar from the left, and a line where the usual number is.
class _Bar extends StatelessWidget {
  const _Bar({required this.share, required this.usual, required this.color});

  static const _thickness = 11.0;
  static const _overhang = 4.0;

  final double share;
  final double? usual;
  final Color color;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: share),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
    builder: (context, share, _) => CustomPaint(
      size: const Size(double.infinity, _thickness + 2 * _overhang),
      painter: _BarPainter(
        share: share,
        usual: usual,
        color: color,
        line: context.colors.text,
        surface: context.colors.subtleSurface,
      ),
    ),
  );
}

class _BarPainter extends CustomPainter {
  const _BarPainter({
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
    final width = size.width - 4;
    const top = _Bar._overhang;
    const bottom = top + _Bar._thickness;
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
  bool shouldRepaint(_BarPainter oldDelegate) =>
      share != oldDelegate.share ||
      usual != oldDelegate.usual ||
      color != oldDelegate.color ||
      line != oldDelegate.line ||
      surface != oldDelegate.surface;
}
