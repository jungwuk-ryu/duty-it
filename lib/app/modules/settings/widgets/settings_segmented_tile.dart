import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// One choice of a [SettingsSegmentedTile].
class SettingsSegment<T> {
  const SettingsSegment({
    required this.value,
    required this.icon,
    required this.label,
  });

  final T value;
  final IconData icon;
  final String label;
}

/// A settings row whose choices sit side by side under its title, so each is
/// one tap away and the picked one shows at a glance. Screen readers hear the
/// choices as a group of radio buttons.
class SettingsSegmentedTile<T> extends StatelessWidget {
  const SettingsSegmentedTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.segments,
    required this.selected,
    required this.onSelected,
  }) : assert(segments.length > 1);

  final IconData icon;
  final String title;
  final String? subtitle;
  final List<SettingsSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsTile(icon: icon, title: title, subtitle: subtitle),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _SegmentedControl<T>(
            segments: segments,
            selected: selected,
            onSelected: onSelected,
          ),
        ),
      ],
    );
  }
}

class _SegmentedControl<T> extends StatelessWidget {
  const _SegmentedControl({
    required this.segments,
    required this.selected,
    required this.onSelected,
  });

  static const _inset = 4.0;
  static const _radius = 14.0;

  final List<SettingsSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onSelected;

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
    required this.onTap,
  });

  final SettingsSegment<T> segment;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Unpicked labels stay readable on the gray track.
    final color = selected ? colors.text : colors.secondaryText;
    return MergeSemantics(
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        child: InkWell(
          onTap: onTap,
          customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(
              _SegmentedControl._radius - _SegmentedControl._inset,
            ),
          ),
          splashFactory: NoSplash.splashFactory,
          highlightColor: colors.text.withValues(alpha: .05),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(segment.icon, size: 20, color: color),
                  const SizedBox(height: 4),
                  // Shrinks rather than breaks a short label apart when
                  // very large text leaves the segment too narrow.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      segment.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        height: 1.3,
                      ),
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
