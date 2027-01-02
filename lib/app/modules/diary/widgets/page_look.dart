import 'package:flutter/material.dart';

/// What the small pages of the diary are made of.
class PageLook {
  PageLook.of(BuildContext context)
    : _isNight = Theme.of(context).brightness == Brightness.dark;

  final bool _isNight;

  static const shape = BorderRadius.all(Radius.circular(18));

  Color get ink => Color(_isNight ? 0xFFF3F4F7 : 0xFF15171C);
  Color get quiet => Color(_isNight ? 0xFFB4B8C1 : 0xFF5A5E67);

  /// Where a photo is still to come.
  Color get noPhoto => Color(_isNight ? 0xFF4A4D55 : 0xFF8B909B);

  BoxDecoration get paper => BoxDecoration(
    color: Color(_isNight ? 0xFF2C2D32 : 0xFFFFFFFF),
    borderRadius: shape,
    border: Border.all(
      color: Color(_isNight ? 0x1AFFFFFF : 0x14000000),
      width: .5,
    ),
    boxShadow: [
      BoxShadow(
        color: Color(_isNight ? 0x66000000 : 0x2E1B2440),
        blurRadius: 18,
        spreadRadius: -8,
        offset: const Offset(0, 8),
      ),
    ],
  );
}
