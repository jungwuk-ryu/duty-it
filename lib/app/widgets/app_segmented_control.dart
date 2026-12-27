import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// One choice of an [AppSegmentedControl].
class AppSegment<T> {
  const AppSegment({
    required this.value,
    required this.label,
    this.icon,
    this.semanticLabel,
  });

  final T value;
  final String label;
  final IconData? icon;

  /// What a screen reader says in place of [label], when the label is
  /// written in a way that reads badly aloud, such as "3km".
  final String? semanticLabel;
}

/// Choices side by side on a gray track, the picked one on a lifted thumb
/// that slides to it, so each is one tap away and the pick shows at a glance.
/// Screen readers hear the choices as a group of radio buttons.
class AppSegmentedControl<T> extends StatelessWidget {
  const AppSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelected,
    this.isCompact = false,
  }) : assert(segments.length > 1);

  static const _inset = 4.0;
  static const _radius = 14.0;

  final List<AppSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;

  /// Lower and with smaller labels, for one beside a heading.
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final index = segments.indexWhere((s) => s.value == selected);
    final motion = DuoMotion.durationOf(context) == Duration.zero
        ? Duration.zero
        : const Duration(milliseconds: 220);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(_radius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(_inset),
        child: Stack(
          children: [
            if (index >= 0)
              Positioned.fill(
                child: AnimatedAlign(
                  duration: motion,
                  curve: Curves.easeOutCubic,
                  alignment: AlignmentDirectional(
                    -1 + 2 * index / (segments.length - 1),
                    0,
                  ),
                  child: FractionallySizedBox(
                    widthFactor: 1 / segments.length,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        // A lifted thumb: white on the light track, and a
                        // lighter gray than the track in the dark.
                        color: dark ? colors.border : colors.surface,
                        borderRadius: BorderRadius.circular(_radius - _inset),
                        boxShadow: dark
                            ? null
                            : const [
                                BoxShadow(
                                  color: Color(0x141F2937),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ],
                      ),
                    ),
                  ),
                ),
              ),
            // Its own ink layer, so a pressed segment shows above the track
            // and the thumb rather than under them on the card.
            Material(
              type: MaterialType.transparency,
              child: Semantics(
                container: true,
                role: SemanticsRole.radioGroup,
                child: Row(
                  children: [
                    for (final segment in segments)
                      Expanded(
                        child: _Segment(
                          segment: segment,
                          selected: segment.value == selected,
                          isCompact: isCompact,
                          onTap: () => onSelected(segment.value),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment<T> extends StatelessWidget {
  const _Segment({
    required this.segment,
    required this.selected,
    required this.isCompact,
    required this.onTap,
  });

  final AppSegment<T> segment;
  final bool selected;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Unpicked labels stay readable on the gray track.
    final color = selected ? colors.text : colors.secondaryText;
    final icon = segment.icon;
    final spoken = segment.semanticLabel;
    // Shrinks rather than breaks a short label apart when very large text
    // leaves the segment too narrow.
    Widget label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        segment.label,
        maxLines: 1,
        style: TextStyle(
          color: color,
          fontSize: icon == null && !isCompact ? 14 : 13,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          height: 1.3,
        ),
      ),
    );
    if (spoken != null) {
      label = Semantics(label: spoken, excludeSemantics: true, child: label);
    }
    return MergeSemantics(
      child: RadioSemantics(
        isChosen: selected,
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              AppSegmentedControl._radius - AppSegmentedControl._inset,
            ),
          ),
          splashFactory: NoSplash.splashFactory,
          highlightColor: colors.text.withValues(alpha: .05),
          child: ConstrainedBox(
            // The track around it is touched along with it.
            constraints: BoxConstraints(minHeight: isCompact ? 36 : 48),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 6,
                vertical: isCompact ? 5 : 9,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 20, color: color),
                    const SizedBox(height: 4),
                  ],
                  label,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
