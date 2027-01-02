import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/duty_palette.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The colors [type] can wear, each with its letter in it as on the calendar.
class DutyColorPicker extends StatelessWidget {
  const DutyColorPicker({
    super.key,
    required this.type,
    required this.onSelected,
  });

  /// As it is written down so far.
  final DutyType type;

  /// Null for the one of its kind.
  final ValueChanged<String?> onSelected;

  static const _columns = 7;
  static const _gap = 6.0;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final usual = _usual(context);
    final names = [
      null,
      for (final name in DutyPalette.names.keys)
        // It is there already, as the first of them.
        if (name == type.color ||
            DutyPalette.toneOf(name, isDark: isDark) != usual)
          name,
    ];
    return LayoutBuilder(
      builder: (context, room) {
        final side = math.min(
          48.0,
          (room.maxWidth - _gap * (_columns - 1)) / _columns,
        );
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final name in names)
              _Swatch(
                type: type,
                color: name,
                side: side,
                isSelected: name == type.color,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelected(name);
                },
              ),
          ],
        );
      },
    );
  }

  /// What everyone starts with goes back to what it was; what somebody made
  /// goes along with the duty of its kind.
  DutyTone _usual(BuildContext context) {
    final colors = DutyColors.of(context);
    return type.isBasic
        ? (colors.isDark ? DutyColors.dark : DutyColors.light).toneOf(type.kind)
        : colors.toneOf(type.kind);
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.type,
    required this.color,
    required this.side,
    required this.isSelected,
    required this.onTap,
  });

  final DutyType type;
  final String? color;
  final double side;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = type.wearing(color);
    final tile = DutyTile(look, size: side - 8, radius: 12);
    return RadioSemantics(
      isChosen: isSelected,
      child: Semantics(
        label: color == null ? '기본색' : DutyPalette.names[color] ?? color,
        excludeSemantics: true,
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: side,
            height: side,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? context.colors.text : Colors.transparent,
                width: 2,
              ),
            ),
            child: color == null && type.isBasic
                // The one it has now is no longer that of its kind.
                ? OwnDutyColors.off(child: tile)
                : tile,
          ),
        ),
      ),
    );
  }
}
