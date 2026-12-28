import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:flutter/painting.dart';

/// The colors of each tone: a soft fill for marks in the month, and a strong
/// ink for the dots and bars that name it beside text.
extension CalendarToneColors on AppPalette {
  Color toneFill(CalendarTone tone) => switch (tone) {
    CalendarTone.application => calendarViolet,
    CalendarTone.deadline => calendarPink,
    CalendarTone.event => calendarBlue,
    CalendarTone.opening => calendarGreen,
    CalendarTone.neutral => calendarNeutral,
  };

  Color toneInk(CalendarTone tone) => switch (tone) {
    CalendarTone.application => violet,
    CalendarTone.deadline => accent,
    CalendarTone.event => link,
    CalendarTone.opening => positive,
    CalendarTone.neutral => muted,
  };

  /// Text on the tone's fill. Marks are small, so their text is the ink drawn
  /// a little toward the text color, enough to read at their size; the user's
  /// own plans are a gray.
  Color toneText(CalendarTone tone) => switch (tone) {
    CalendarTone.application => AppColors.white,
    CalendarTone.neutral => secondaryText,
    _ => Color.lerp(toneInk(tone), text, .15)!,
  };

  /// What stands back on the tone's fill, such as a day gone by.
  Color toneQuiet(CalendarTone tone) => tone == CalendarTone.application
      ? AppColors.white.withValues(alpha: .86)
      : muted;
}
