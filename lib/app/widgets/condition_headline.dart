import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A part of a [ConditionHeadline]: a condition to tap, or, without [onTap],
/// the words between.
class HeadlinePart {
  const HeadlinePart.words(this.text)
    : hint = '',
      isSet = false,
      onTap = null,
      icon = null;

  const HeadlinePart.condition(
    this.text, {
    required this.hint,
    required this.isSet,
    required VoidCallback this.onTap,
    this.icon,
  });

  final String text;

  /// What a tap does, for a screen reader.
  final String hint;

  /// Whether it narrows the list, which shows in color.
  final bool isSet;
  final VoidCallback? onTap;
  final IconData? icon;
}

/// A page's title and its list's main conditions in one sentence: "예비
/// 간호사를 위한 전국 병원·시설 공고". A tap on whom, where or what changes it.
class ConditionHeadline extends StatelessWidget {
  const ConditionHeadline({
    super.key,
    required this.opening,
    required this.rest,
    this.trailing,
    this.fontSize = 25,
  });

  /// The first line, whose parts follow each other without a space.
  final List<HeadlinePart> opening;
  final List<HeadlinePart> rest;

  /// A way onward that sits at the end of the first line, or above it where
  /// the two do not fit.
  final Widget? trailing;

  /// Smaller where another title is above it.
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final first = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [for (final part in opening) _build(part)],
    );
    return Semantics(
      container: true,
      header: true,
      label: [
        [for (final part in opening) part.text].join(),
        for (final part in rest) part.text,
      ].join(' '),
      explicitChildNodes: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (trailing case final trailing?)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                // Where they do not fit, the way onward goes above.
                verticalDirection: VerticalDirection.up,
                spacing: 8,
                runSpacing: 6,
                children: [first, trailing],
              )
            else
              first,
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [for (final part in rest) _build(part)],
            ),
          ],
        ),
      ),
    );
  }

  Widget _build(HeadlinePart part) {
    final style = TextStyle(
      fontSize: fontSize,
      fontWeight: FontWeight.w800,
      letterSpacing: -.7,
      height: 1.35,
    );
    return part.onTap == null
        ? _Words(part.text, style: style)
        : _Condition(part, style: style);
  }
}

/// The words between, which the sentence is read out with as a whole.
class _Words extends StatelessWidget {
  const _Words(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(text, style: style.copyWith(color: context.colors.text)),
  );
}

class _Condition extends StatelessWidget {
  const _Condition(this.part, {required this.style});

  final HeadlinePart part;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final HeadlinePart(:text, :hint, :isSet, :icon, :onTap) = part;
    final color = isSet ? colors.accent : colors.text;
    return Semantics(
      button: true,
      label: '$hint, 지금은 $text',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap?.call();
        },
        child: Container(
          // Smaller words are as easy to hit.
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isSet
                            ? colors.accent.withValues(alpha: .4)
                            : colors.disabled.withValues(alpha: .6),
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    AppUtils.keepWords(text),
                    style: style.copyWith(color: color),
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 19, color: colors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
