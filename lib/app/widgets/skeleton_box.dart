import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/widgets.dart';

/// Where something is about to load.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    required this.height,
    this.width,
    this.radius = 8,
    this.color,
  });

  final double height;
  final double? width;
  final double radius;

  /// For a box on a surface that has the usual color itself.
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: color ?? context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}
