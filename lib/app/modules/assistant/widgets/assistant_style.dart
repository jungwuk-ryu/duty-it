import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';

/// The assistant's colors, from the app's palette where it has them, in
/// light and dark.
class AssistantColors {
  const AssistantColors._(this.palette, this.dark);

  factory AssistantColors.of(BuildContext context) => AssistantColors._(
    context.colors,
    Theme.of(context).brightness == Brightness.dark,
  );

  final AppPalette palette;
  final bool dark;

  Color get canvas => palette.canvas;
  Color get surface => palette.surface;
  Color get text => palette.text;
  Color get secondary => palette.secondaryText;
  Color get muted => palette.muted;
  Color get icon => palette.icon;
  Color get accent => palette.accent;
  Color get accentSurface => palette.accentSurface;

  /// Links in answers, in the red the assistant writes in rather than the
  /// app's link blue, so the screen keeps to 듀잇's own color.
  Color get link => accentInk;
  Color get success => palette.positive;
  Color get successSurface => palette.calendarGreen;

  /// The darker red that reads as "selected" on light surfaces.
  Color get accentInk => dark ? palette.accent : const Color(0xFFA63129);
  Color get bubble => palette.mutedSurface;
  Color get fill => palette.mutedSurface;

  /// An inset on a card. The dark palette's subtle surface is the card's
  /// own color, so in dark it is a step lighter instead.
  Color get subtleFill =>
      dark ? const Color(0xFF232326) : palette.subtleSurface;
  Color get cardBorder => dark ? palette.border : const Color(0xFFE9EAEE);
  Color get hairline =>
      dark ? const Color(0xFF2C2D33) : const Color(0xFFF0F1F3);
  Color get rule => dark ? const Color(0xFF2C2D33) : const Color(0xFFEEF0F2);
  Color get toast => dark ? const Color(0xFF3A3A3F) : const Color(0xFF2C2B2B);
  Color get toastAccent => const Color(0xFFFFB4AE);
  Color get strong => dark ? const Color(0xFFF3F4F6) : const Color(0xFF242323);
  Color get onStrong => dark ? const Color(0xFF1C1C1E) : Colors.white;
  Color get warningSurface =>
      dark ? const Color(0xFF3A3020) : const Color(0xFFFFF6E5);
  Color get warningInk =>
      dark ? const Color(0xFFF2C27B) : const Color(0xFF6B4100);
  Color get infoSurface =>
      dark ? const Color(0xFF26282D) : const Color(0xFFECEEF1);
  Color get blueSurface => palette.calendarBlue;
  Color get pinkSurface => palette.calendarPink;
  Color get disabled => palette.disabled;

  /// The ink and surface for one of the widget tones: default, muted,
  /// primary, success, warning, danger or info.
  (Color ink, Color surface) tone(String? name) => switch (name) {
    'primary' => (accentInk, accentSurface),
    'success' => (success, successSurface),
    'warning' => (warningInk, warningSurface),
    'danger' => (
      dark ? const Color(0xFFFF8A80) : const Color(0xFFC4271D),
      dark ? const Color(0xFF3A1F1D) : const Color(0xFFFDECEA),
    ),
    'info' => (
      dark ? const Color(0xFF9DB6FF) : const Color(0xFF395ADD),
      dark ? const Color(0xFF1E2638) : const Color(0xFFE1F0FF),
    ),
    'muted' => (muted, subtleFill),
    _ => (text, fill),
  };

  /// The text color for a tone, with plain text for the default.
  Color ink(String? tone) =>
      tone == null || tone == 'default' ? text : this.tone(tone).$1;

  List<BoxShadow> get cardShadow => dark
      ? const [
          BoxShadow(
            color: Color(0x40000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x0A242323),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: Color(0x12242323),
            blurRadius: 36,
            offset: Offset(0, 14),
          ),
        ];

  List<BoxShadow> get softShadow => dark
      ? const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ]
      : const [
          BoxShadow(
            color: Color(0x0A242323),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
          BoxShadow(
            color: Color(0x0A242323),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ];
}

/// The motion the assistant moves with.
abstract final class AssistantMotion {
  /// Settles quickly and lands softly: things that arrive.
  static const Curve arrive = Cubic(.16, 1, .3, 1);

  /// A light press and release.
  static const Curve press = Cubic(.2, .8, .2, 1);

  static const Duration rise = Duration(milliseconds: 700);
  static const Duration quick = Duration(milliseconds: 240);

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Text sizes from the assistant's screens.
abstract final class AssistantText {
  static TextStyle body(AssistantColors colors) => TextStyle(
    fontSize: 15,
    height: 1.7,
    letterSpacing: -0.15,
    color: colors.text,
  );

  static TextStyle caption(AssistantColors colors) => TextStyle(
    fontSize: 12,
    height: 1.5,
    fontWeight: FontWeight.w600,
    color: colors.muted,
  );
}
