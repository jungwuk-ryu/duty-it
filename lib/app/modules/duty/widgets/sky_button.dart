import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The one thing to do on a card under a sky, in the ink of it.
class SkyButton extends StatelessWidget {
  const SkyButton({
    super.key,
    required this.sky,
    required this.icon,
    required this.label,
    required this.onTap,
    this.semanticLabel,
  });

  final DutySky sky;
  final IconData icon;
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: onTap,
    icon: Icon(icon, size: 18, color: sky.inverse),
    label: Text(label, semanticsLabel: semanticLabel),
    style: TextButton.styleFrom(
      backgroundColor: sky.ink,
      foregroundColor: sky.inverse,
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
      shape: const StadiumBorder(),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 14.5,
        fontWeight: FontWeight.w800,
        letterSpacing: -.3,
      ),
    ),
  );
}
