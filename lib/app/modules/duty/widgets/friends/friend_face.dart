import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/shared_roster.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:flutter/material.dart';

/// Somebody's name in short, on a color it always has. Whoever shows it says
/// the name beside it.
class FriendFace extends StatelessWidget {
  const FriendFace({super.key, required this.name, this.size = 40})
    : isMe = false,
      icon = null;

  /// Me among my friends.
  const FriendFace.me({super.key, this.size = 40})
    : name = '나',
      isMe = true,
      icon = null;

  /// Something that is no person, in a row with some who are.
  const FriendFace.icon(IconData this.icon, {super.key, this.size = 40})
    : name = '',
      isMe = false;

  final String name;
  final bool isMe;
  final double size;
  final IconData? icon;

  /// Dark enough for white letters, and none of them the red of the app.
  static const _tones = [
    (Color(0xFFBF5F70), Color(0xFFA7364C)),
    (Color(0xFF7F58C4), Color(0xFF5E37A6)),
    (Color(0xFF4E7CD7), Color(0xFF2650B9)),
    (Color(0xFFA5722E), Color(0xFF8F4F0F)),
    (Color(0xFF328C70), Color(0xFF136951)),
    (Color(0xFFB76285), Color(0xFF973E64)),
    (Color(0xFF4E81AC), Color(0xFF2A5F8E)),
    (Color(0xFF62873C), Color(0xFF446821)),
    (Color(0xFF6B78CE), Color(0xFF424DAF)),
    (Color(0xFFBE6253), Color(0xFF9E4032)),
    (Color(0xFF41897A), Color(0xFF216959)),
    (Color(0xFF8971BA), Color(0xFF654B9E)),
  ];

  /// The name settles it: somebody in a room, asking me and among my friends
  /// has another number each time.
  static (Color, Color) _toneOf(String name) {
    final sum = name.trim().codeUnits.fold(
      7,
      (sum, unit) => (sum * 31 + unit) & 0xFFFFFF,
    );
    // Without the higher bits, names that end alike would look alike.
    return _tones[(sum ^ sum >> 9) % _tones.length];
  }

  static final _koreanName = RegExp(r'^[가-힣]{2,3}$');

  /// 박지수 is 지수 where two letters fit and 지 where one does. Of any other
  /// name it is the first letter.
  static String shortOf(String name, {bool isOneLetter = false}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    if (_koreanName.hasMatch(trimmed)) {
      final given = trimmed.substring(trimmed.length - 2);
      return isOneLetter ? given[0] : given;
    }
    return trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final icon = this.icon;
    final (top, bottom) = isMe
        ? (AppColors.main, AppColors.main)
        : _toneOf(name);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: icon == null ? null : colors.mutedSurface,
          gradient: icon != null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [top, bottom],
                ),
        ),
        child: icon != null
            ? Icon(icon, size: size * .5, color: colors.secondaryText)
            : Text(
                isMe ? name : shortOf(name, isOneLetter: size < 34),
                maxLines: 1,
                softWrap: false,
                // The circle does not grow, so neither does it.
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: AppColors.white,
                  fontSize: size * (size < 34 ? .42 : .33),
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.3,
                  height: 1.2,
                ),
              ),
      ),
    );
  }
}

/// Adds how somebody's day stands to their face, as a small sign at its edge.
class FaceWithState extends StatelessWidget {
  const FaceWithState({super.key, required this.face, required this.now});

  final FriendFace face;
  final PersonNow now;

  static const _extent = 20.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    // Far enough out to leave the letters alone.
    width: face.size + 9,
    height: face.size + 7,
    child: Stack(
      children: [
        face,
        PositionedDirectional(
          end: 0,
          bottom: 0,
          child: Container(
            width: _extent,
            height: _extent,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: context.colors.subtleSurface,
              shape: BoxShape.circle,
            ),
            child: _sign(context),
          ),
        ),
      ],
    ),
  );

  Widget _sign(BuildContext context) {
    final type = now.type;
    if (now.state == PersonState.working && type != null) {
      return DutyFill(
        kind: type.kind,
        radius: _extent / 2,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: DutyLetterText(type, size: 10),
          ),
        ),
      );
    }
    final (icon, ink) = switch (now.state) {
      PersonState.free => (Icons.check_rounded, Colors.white),
      PersonState.beforeWork => (
        Icons.schedule_rounded,
        DutyColors.of(context).warnInk,
      ),
      PersonState.working => (Icons.work_rounded, Colors.white),
      PersonState.sleeping => (Icons.bedtime_rounded, Colors.white),
      PersonState.unknown => (
        Icons.question_mark_rounded,
        context.colors.secondaryText,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: now.state.colorIn(context),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 11, color: ink),
    );
  }
}

extension PersonStateLook on PersonState {
  String get label => switch (this) {
    PersonState.free => '쉬는 중',
    PersonState.beforeWork => '출근 전',
    PersonState.working => '근무 중',
    PersonState.sleeping => '나이트 뒤',
    PersonState.unknown => '아직 몰라요',
  };

  /// Told apart by people with color blindness too, side by side in a bar.
  Color colorIn(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return switch (this) {
      PersonState.free =>
        isDark ? const Color(0xFF2A9F80) : const Color(0xFF12876A),
      PersonState.beforeWork => const Color(0xFFE3A019),
      PersonState.working => isDark ? const Color(0xFFD8534A) : AppColors.main,
      PersonState.sleeping => DutyColors.of(context).night.chart,
      PersonState.unknown => DutyColors.of(context).outline,
    };
  }
}
