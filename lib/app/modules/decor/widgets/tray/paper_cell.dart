import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:flutter/material.dart';

/// A paper to choose, with a piece of it to look at.
class PaperCell extends StatelessWidget {
  const PaperCell({
    super.key,
    required this.name,
    this.spoken,
    required this.isOn,
    required this.onTap,
    this.width = 62,
    required this.picture,
  });

  final String name;
  final String? spoken;
  final bool isOn;
  final VoidCallback onTap;
  final double width;
  final Widget picture;

  @override
  Widget build(BuildContext context) {
    final isWide = width > 80 || TraySpread.of(context);
    final radius = BorderRadius.circular(isWide ? 11 : 9);
    return TrayCell(
      label: spoken ?? name,
      isOn: isOn,
      onTap: onTap,
      width: width,
      height: 82,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
        child: Column(
          children: [
            Container(
              height: 48,
              width: isWide ? double.infinity : 50,
              foregroundDecoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: context.colors.text.withValues(alpha: .1),
                ),
              ),
              child: ClipRRect(borderRadius: radius, child: picture),
            ),
            Expanded(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    name,
                    maxLines: 1,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
