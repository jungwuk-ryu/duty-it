import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// The rounded tile that leads a row with its icon, as in settings and the
/// alarm list.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.enabled = true,
    this.background,
    this.color,
  });

  static const size = 36.0;

  final IconData icon;
  final bool enabled;

  /// The tile's fill. A quiet gray unless the row has a color of its own.
  final Color? background;

  /// The icon's color. The text color unless the row has a color of its own.
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background ?? context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Icon(
      icon,
      size: 20,
      color: enabled ? color ?? context.colors.text : context.colors.disabled,
    ),
  );
}
