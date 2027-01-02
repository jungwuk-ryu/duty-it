import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:flutter/material.dart';

/// The colors somebody can give a duty instead of the one that goes with its
/// kind. Only the name is kept, so that each look has its own shade of it.
abstract final class DutyPalette {
  /// By the name the account knows them under, which never changes, in the
  /// order they are offered. The first six are those of the kinds.
  static const names = {
    'yellow': '노랑',
    'coral': '산호',
    'indigo': '남색',
    'mint': '민트',
    'sky': '하늘',
    'gray': '회색',
    'pink': '분홍',
    'red': '빨강',
    'orange': '주황',
    'green': '초록',
    'blue': '파랑',
    'lavender': '연보라',
    'purple': '보라',
    'black': '검정',
  };

  /// Null for a name only a newer app knows.
  static DutyTone? toneOf(String? name, {required bool isDark}) =>
      (isDark ? _dark : _light)[name];

  static final _light = {
    ..._kinds(DutyColors.light),
    'pink': const DutyTone(
      top: Color(0xFFFFD6E7),
      bottom: Color(0xFFFFADCF),
      ink: Color(0xFF6E1242),
      chart: Color(0xFFE85A9B),
    ),
    'red': const DutyTone(
      top: Color(0xFFD9434A),
      bottom: Color(0xFFB4242B),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFFC92F36),
    ),
    'orange': const DutyTone(
      top: Color(0xFFFFCD9A),
      bottom: Color(0xFFFFA449),
      ink: Color(0xFF5A2800),
      chart: Color(0xFFEF7F1A),
    ),
    'green': const DutyTone(
      top: Color(0xFF2A8A58),
      bottom: Color(0xFF176A3D),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF1F7D4B),
    ),
    'blue': const DutyTone(
      top: Color(0xFF3579DE),
      bottom: Color(0xFF1B57BD),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF2B6BD1),
    ),
    'lavender': const DutyTone(
      top: Color(0xFFE9DEFF),
      bottom: Color(0xFFD0BAFF),
      ink: Color(0xFF43218A),
      chart: Color(0xFFA583F0),
    ),
    'purple': const DutyTone(
      top: Color(0xFF9650D6),
      bottom: Color(0xFF6F2DB0),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF8A43CB),
    ),
    'black': const DutyTone(
      top: Color(0xFF4A4F5A),
      bottom: Color(0xFF2B2F38),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF3A3F49),
    ),
  };

  static final _dark = {
    ..._kinds(DutyColors.dark),
    'pink': const DutyTone(
      top: Color(0xFF4C1C35),
      bottom: Color(0xFF612343),
      ink: Color(0xFFFFADD1),
      chart: Color(0xFFD85A92),
    ),
    'red': const DutyTone(
      top: Color(0xFFD9434A),
      bottom: Color(0xFFB4242B),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFFE0545B),
    ),
    'orange': const DutyTone(
      top: Color(0xFF4F2D0C),
      bottom: Color(0xFF653A10),
      ink: Color(0xFFFFC07F),
      chart: Color(0xFFD07A22),
    ),
    'green': const DutyTone(
      top: Color(0xFF2A8A58),
      bottom: Color(0xFF176A3D),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF35A06B),
    ),
    'blue': const DutyTone(
      top: Color(0xFF3579DE),
      bottom: Color(0xFF1B57BD),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF4A8DF0),
    ),
    'lavender': const DutyTone(
      top: Color(0xFF332752),
      bottom: Color(0xFF413169),
      ink: Color(0xFFD0BAFF),
      chart: Color(0xFF8E74D8),
    ),
    'purple': const DutyTone(
      top: Color(0xFF9650D6),
      bottom: Color(0xFF6F2DB0),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFFA066E2),
    ),
    // It would be lost on the dark of the page.
    'black': const DutyTone(
      top: Color(0xFF636A7A),
      bottom: Color(0xFF4A5060),
      ink: Color(0xFFFFFFFF),
      chart: Color(0xFF8A91A1),
    ),
  };

  static Map<String, DutyTone> _kinds(DutyColors colors) => {
    'yellow': colors.day,
    'coral': colors.evening,
    'indigo': colors.night,
    'mint': colors.off,
    'sky': colors.leave,
    'gray': colors.education,
  };
}
