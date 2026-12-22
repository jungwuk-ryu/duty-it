import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/material.dart';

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
  final List<AppSegment<T>> segments;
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
          child: AppSegmentedControl<T>(
            segments: segments,
            selected: selected,
            onSelected: onSelected,
          ),
        ),
      ],
    );
  }
}
