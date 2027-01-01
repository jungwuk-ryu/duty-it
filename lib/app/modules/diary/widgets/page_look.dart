import 'package:flutter/material.dart';

/// What the small pages of the diary are made of.
class PageLook {
  PageLook.of(BuildContext context)
    : _isNight = Theme.of(context).brightness == Brightness.dark;

  final bool _isNight;

  static const shape = BorderRadius.all(Radius.circular(16));

  Color get ink => Color(_isNight ? 0xFFF2EDE3 : 0xFF2B2620);
  Color get quiet => Color(_isNight ? 0xFFC9C1B2 : 0xFF5E574C);

  BoxDecoration get paper => BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: _isNight
          ? const [Color(0xFF322E27), Color(0xFF28251F)]
          : const [Color(0xFFFFFFFF), Color(0xFFFFF9EC)],
    ),
    borderRadius: shape,
    border: Border.all(
      color: Color(_isNight ? 0x1FFFFFFF : 0x293C321E),
      width: .5,
    ),
    boxShadow: const [
      BoxShadow(
        color: Color(0x73281E0A),
        blurRadius: 20,
        spreadRadius: -14,
        offset: Offset(0, 12),
      ),
    ],
  );
}
