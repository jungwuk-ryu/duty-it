import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/duty_palette.dart';
import 'package:duty_it/app/modules/duty/own_duty_colors.dart';
import 'package:flutter/material.dart';

/// The colors one kind of duty wears wherever it shows: on the calendar, on
/// a brush, on a chart.
@immutable
class DutyTone {
  const DutyTone({
    required this.top,
    required this.bottom,
    required this.ink,
    required this.chart,
  });

  final Color top;
  final Color bottom;

  /// Letters on it.
  final Color ink;

  /// Its bar in a chart, told apart from the others by people with color
  /// blindness too.
  final Color chart;

  LinearGradient get fill => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [top, bottom],
  );
}

/// The palette of the duty space, on top of the app's own.
@immutable
class DutyColors extends ThemeExtension<DutyColors> {
  const DutyColors._({
    required this.isDark,
    required this.day,
    required this.evening,
    required this.night,
    required this.off,
    required this.leave,
    required this.education,
    required this.standby,
    required this.recovery,
    required this.warn,
    required this.warnInk,
    required this.warnSurface,
    required this.warnSurfaceInk,
    required this.alarm,
    required this.alarmInk,
    required this.ok,
    required this.okSurface,
    required this.sunday,
    required this.saturday,
    required this.outline,
  });

  final bool isDark;
  final DutyTone day;
  final DutyTone evening;
  final DutyTone night;
  final DutyTone off;
  final DutyTone leave;
  final DutyTone education;

  /// Being on call, hatched, and duties nobody explained yet, in dashes.
  final DutyTone standby;

  /// The day off a night's work is slept away on, in a chart.
  final Color recovery;

  /// Too short a rest, and the letters on it.
  final Color warn;
  final Color warnInk;
  final Color warnSurface;
  final Color warnSurfaceInk;

  /// A rest too short after nights in a row.
  final Color alarm;
  final Color alarmInk;

  final Color ok;
  final Color okSurface;
  final Color sunday;
  final Color saturday;

  /// The dashes around a day nothing is known of.
  final Color outline;

  /// Those of the paper the calendar lies on come with its theme.
  static DutyColors of(BuildContext context) {
    final theme = Theme.of(context);
    return (theme.extension<DutyColors>() ??
            (theme.brightness == Brightness.dark ? dark : light))
        .wearing(OwnDutyColors.of(context));
  }

  static final _worn = Expando<(OwnColors, DutyColors)>();

  /// With what somebody gave the duties everyone has in place of the colors
  /// of their kinds, in charts and on friends as well: one duty is one color.
  DutyColors wearing(OwnColors own) {
    if (own.isEmpty) return this;
    if (_worn[this] case (final before, final colors) when before == own) {
      return colors;
    }
    DutyTone tone(DutyKind kind, DutyTone usual) =>
        DutyPalette.toneOf(own[kind], isDark: isDark) ?? usual;
    final off = tone(DutyKind.off, this.off);
    final colors = _with(
      day: tone(DutyKind.day, day),
      evening: tone(DutyKind.evening, evening),
      night: tone(DutyKind.night, night),
      off: off,
      leave: tone(DutyKind.leave, leave),
      education: tone(DutyKind.education, education),
      recovery: off == this.off
          ? recovery
          : Color.lerp(off.chart, isDark ? Colors.black : Colors.white, .5),
    );
    _worn[this] = (own, colors);
    return colors;
  }

  /// The duties look the same on every paper. What is written around them has
  /// to be read on it.
  @override
  DutyColors copyWith({Color? sunday, Color? saturday, Color? outline}) =>
      _with(sunday: sunday, saturday: saturday, outline: outline);

  DutyColors _with({
    DutyTone? day,
    DutyTone? evening,
    DutyTone? night,
    DutyTone? off,
    DutyTone? leave,
    DutyTone? education,
    Color? recovery,
    Color? sunday,
    Color? saturday,
    Color? outline,
  }) => DutyColors._(
    isDark: isDark,
    day: day ?? this.day,
    evening: evening ?? this.evening,
    night: night ?? this.night,
    off: off ?? this.off,
    leave: leave ?? this.leave,
    education: education ?? this.education,
    standby: standby,
    recovery: recovery ?? this.recovery,
    warn: warn,
    warnInk: warnInk,
    warnSurface: warnSurface,
    warnSurfaceInk: warnSurfaceInk,
    alarm: alarm,
    alarmInk: alarmInk,
    ok: ok,
    okSurface: okSurface,
    sunday: sunday ?? this.sunday,
    saturday: saturday ?? this.saturday,
    outline: outline ?? this.outline,
  );

  @override
  DutyColors lerp(DutyColors? other, double t) =>
      other == null || t < .5 ? this : other;

  /// What [type] wears: the color it was given, or the one of its kind.
  DutyTone toneFor(DutyType type) =>
      DutyPalette.toneOf(type.color, isDark: isDark) ?? toneOf(type.kind);

  DutyTone toneOf(DutyKind kind) => switch (kind) {
    DutyKind.day => day,
    DutyKind.evening => evening,
    DutyKind.night => night,
    DutyKind.off => off,
    DutyKind.leave => leave,
    DutyKind.education => education,
    DutyKind.call || DutyKind.unknown => standby,
  };

  static const light = DutyColors._(
    isDark: false,
    day: DutyTone(
      top: Color(0xFFFFE49E),
      bottom: Color(0xFFFFC94F),
      ink: Color(0xFF5C3800),
      chart: Color(0xFFE8A60F),
    ),
    evening: DutyTone(
      top: Color(0xFFFFC9BA),
      bottom: Color(0xFFFF9F86),
      ink: Color(0xFF6A1C09),
      chart: Color(0xFFEA5640),
    ),
    night: DutyTone(
      top: Color(0xFF5A60EE),
      bottom: Color(0xFF3137B8),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF333ADC),
    ),
    off: DutyTone(
      top: Color(0xFFD9F6EC),
      bottom: Color(0xFFB5EAD8),
      ink: Color(0xFF055A49),
      chart: Color(0xFF36C8A2),
    ),
    leave: DutyTone(
      top: Color(0xFFDFECFF),
      bottom: Color(0xFFC3DAFF),
      ink: Color(0xFF164A9C),
      chart: Color(0xFF5A95EA),
    ),
    education: DutyTone(
      top: Color(0xFFEFF1F5),
      bottom: Color(0xFFDEE2E9),
      ink: Color(0xFF343C49),
      chart: Color(0xFFA3ABB9),
    ),
    standby: DutyTone(
      top: Color(0xFFEFF1F5),
      bottom: Color(0xFFDEE2E9),
      ink: Color(0xFF343C49),
      chart: Color(0xFFA3ABB9),
    ),
    recovery: Color(0xFFC5EBDF),
    warn: Color(0xFFF5A50B),
    warnInk: Color(0xFF3A2400),
    warnSurface: Color(0xFFFFF3D6),
    warnSurfaceInk: Color(0xFF6A4100),
    alarm: Color(0xFFFF6B4A),
    alarmInk: Color(0xFF2E0D05),
    ok: Color(0xFF0A765C),
    okSurface: Color(0xFFE2F6EF),
    sunday: Color(0xFFC7312F),
    saturday: Color(0xFF2D66CF),
    outline: Color(0xFFC9CDD5),
  );

  static const dark = DutyColors._(
    isDark: true,
    day: DutyTone(
      top: Color(0xFF4A3A12),
      bottom: Color(0xFF5E4612),
      ink: Color(0xFFFFD675),
      chart: Color(0xFFC09825),
    ),
    evening: DutyTone(
      top: Color(0xFF4D2219),
      bottom: Color(0xFF61281C),
      ink: Color(0xFFFFAD98),
      chart: Color(0xFFCD472C),
    ),
    night: DutyTone(
      top: Color(0xFF555BF0),
      bottom: Color(0xFF363CC4),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF6C67FE),
    ),
    off: DutyTone(
      top: Color(0xFF123A31),
      bottom: Color(0xFF164638),
      ink: Color(0xFF74E6C6),
      chart: Color(0xFF2A8F72),
    ),
    leave: DutyTone(
      top: Color(0xFF16304F),
      bottom: Color(0xFF1A3A63),
      ink: Color(0xFF9CC4FF),
      chart: Color(0xFF519FD6),
    ),
    education: DutyTone(
      top: Color(0xFF272B34),
      bottom: Color(0xFF2F343F),
      ink: Color(0xFFCBD1DC),
      chart: Color(0xFF6D7482),
    ),
    standby: DutyTone(
      top: Color(0xFF272B34),
      bottom: Color(0xFF2F343F),
      ink: Color(0xFFCBD1DC),
      chart: Color(0xFF6D7482),
    ),
    recovery: Color(0xFF1E5A49),
    warn: Color(0xFFF5A50B),
    warnInk: Color(0xFF3A2400),
    warnSurface: Color(0xFF33260C),
    warnSurfaceInk: Color(0xFFFFC55C),
    alarm: Color(0xFFFF6B4A),
    alarmInk: Color(0xFF2E0D05),
    ok: Color(0xFF4FD8B3),
    okSurface: Color(0xFF12302A),
    sunday: Color(0xFFFF7A7D),
    saturday: Color(0xFF7FA8FF),
    outline: Color(0xFF454852),
  );
}
