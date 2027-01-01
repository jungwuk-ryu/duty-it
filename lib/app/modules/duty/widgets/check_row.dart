import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:flutter/material.dart';

/// Something about a day that either is or is not so.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.icon,
    required this.title,
    required this.isOn,
    required this.onTap,
    this.note,
  });

  final IconData icon;
  final String title;
  final String? note;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        toggled: isOn,
        enabled: true,
        child: SettingsInkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: isOn ? colors.accent : colors.muted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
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
                Icon(
                  isOn
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 24,
                  color: isOn ? colors.accent : colors.disabled,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
