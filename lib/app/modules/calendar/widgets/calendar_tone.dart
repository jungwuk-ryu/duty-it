import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_entry.dart';
import 'package:duty_it/app/modules/calendar/models/calendar_month_data.dart';
import 'package:flutter/painting.dart';

/// The colors dates are told apart by.
enum CalendarHue { violet, red, blue, green, gray }

extension CalendarToneHue on CalendarTone {
  CalendarHue get hue => switch (this) {
    CalendarTone.application => CalendarHue.violet,
    CalendarTone.deadline => CalendarHue.red,
    CalendarTone.event => CalendarHue.blue,
    CalendarTone.opening => CalendarHue.green,
    CalendarTone.neutral => CalendarHue.gray,
  };
}

/// Where a calendar is all about them, a date has the color of what it is
/// about, which is also what is turned on and off beside it.
extension CalendarLayerHue on CalendarLayer {
  CalendarHue get hue => switch (this) {
    CalendarLayer.recruitment => CalendarHue.red,
    CalendarLayer.eventDays => CalendarHue.green,
    CalendarLayer.jobs => CalendarHue.blue,
  };
}

extension CalendarEntryHue on CalendarEntryType {
  CalendarHue get hue => CalendarLayer.of(this)?.hue ?? tone.hue;
}

/// What each color is made of: a soft fill for marks in the month, and a
/// strong ink for the dots and bars that name it beside text.
extension CalendarColors on AppPalette {
  Color hueFill(CalendarHue hue) => switch (hue) {
    CalendarHue.violet => calendarViolet,
    CalendarHue.red => calendarPink,
    CalendarHue.blue => calendarBlue,
    CalendarHue.green => calendarGreen,
    CalendarHue.gray => calendarNeutral,
  };

  /// The fill as the bands of the duties have it, with light from above.
  LinearGradient hueBand(CalendarHue hue, {double opacity = 1}) {
    final fill = hueFill(hue);
    final light = fill.computeLuminance() > .5 ? .28 : .07;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        for (final color in [Color.lerp(fill, AppColors.white, light)!, fill])
          color.withValues(alpha: color.a * opacity),
      ],
    );
  }

  Color hueInk(CalendarHue hue) => switch (hue) {
    CalendarHue.violet => violet,
    CalendarHue.red => accent,
    CalendarHue.blue => link,
    CalendarHue.green => positive,
    CalendarHue.gray => muted,
  };

  /// Text on the hue's fill. Marks are small, so their text is the ink drawn
  /// a little toward the text color, enough to read at their size; the user's
  /// own plans are a gray.
  Color hueText(CalendarHue hue) => switch (hue) {
    CalendarHue.violet => AppColors.white,
    CalendarHue.gray => secondaryText,
    _ => Color.lerp(hueInk(hue), text, .15)!,
  };

  Color toneFill(CalendarTone tone) => hueFill(tone.hue);
  Color toneInk(CalendarTone tone) => hueInk(tone.hue);
  Color toneText(CalendarTone tone) => hueText(tone.hue);

  /// What stands back on the tone's fill, such as a day gone by.
  Color toneQuiet(CalendarTone tone) => tone == CalendarTone.application
      ? AppColors.white.withValues(alpha: .86)
      : muted;
}
