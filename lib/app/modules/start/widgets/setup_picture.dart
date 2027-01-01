import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:flutter/material.dart';

/// What a step of the setup leads to, small, and out of somebody's own roster.
class SetupPicture extends StatelessWidget {
  const SetupPicture(
    this.step, {
    super.key,
    required this.next,
    this.month,
    this.wakesAt,
  });

  static const size = 60.0;

  final SetupStep step;

  /// Their next duty, null while there is none ahead.
  final DutyType? next;

  /// The month to look back on.
  final DutyMonthSummary? month;

  /// When they have to get up next, null while that is not known.
  final DateTime? wakesAt;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sky = DutySky.atMinute(switch (wakesAt) {
      final at? => at.hour * 60 + at.minute,
      null => 5 * 60,
    });
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.surface,
          gradient: step == SetupStep.alarm
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: sky.colors,
                )
              : null,
          border: Border.all(color: colors.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: switch (step) {
          SetupStep.records => _Bars(month),
          SetupStep.alarm => _WakeTime(wakesAt, ink: sky.ink),
          SetupStep.widget => _HomeScreen(next),
          SetupStep.appointments => _Day(next),
          SetupStep.friends => const _TwoFaces(),
        },
      ),
    );
  }
}

/// How often each kind came up.
class _Bars extends StatelessWidget {
  const _Bars(this.month);

  final DutyMonthSummary? month;

  static const _height = 32.0;

  @override
  Widget build(BuildContext context) {
    final month = this.month;
    if (month == null) return const SizedBox.shrink();
    final duty = DutyColors.of(context);
    final counts = [
      for (final kind in const [DutyKind.day, DutyKind.evening, DutyKind.night])
        (duty.toneOf(kind).chart, month.countOfKind(kind)),
      (duty.toneOf(DutyKind.off).chart, month.restDays),
    ];
    final most = counts.fold(1, (most, bar) => math.max(most, bar.$2));
    return SizedBox(
      height: _height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 3,
        children: [
          for (final (color, count) in counts)
            Container(
              width: 7,
              height: math.max(2, _height * count / most),
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WakeTime extends StatelessWidget {
  const _WakeTime(this.at, {required this.ink});

  final DateTime? at;
  final Color ink;

  @override
  Widget build(BuildContext context) => switch (at) {
    final at? => Text(
      DutyWords.clockOf(at),
      // The box around it does not grow, so neither does it.
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: ink,
        fontSize: 17,
        fontWeight: FontWeight.w800,
        letterSpacing: -.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    ),
    null => Icon(Icons.alarm_rounded, size: 28, color: ink),
  };
}

/// The next duty among the apps.
class _HomeScreen extends StatelessWidget {
  const _HomeScreen(this.next);

  final DutyType? next;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget line(double width) => Container(
      width: width,
      height: 3,
      decoration: BoxDecoration(
        color: colors.disabled,
        borderRadius: BorderRadius.circular(2),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        Container(
          width: 42,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: colors.mutedSurface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            spacing: 4,
            children: [
              DutyTile(next, size: 20, radius: 6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 3,
                children: [line(11), line(7)],
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            for (var i = 0; i < 3; i++)
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A day of the roster with what else there is on it.
class _Day extends StatelessWidget {
  const _Day(this.next);

  final DutyType? next;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    Widget name(Color color, double width) => Container(
      width: width,
      height: 5,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DutyTile(next, size: 24, radius: 8),
        const SizedBox(height: 5),
        name(duty.toneOf(DutyKind.leave).chart, 32),
        const SizedBox(height: 3),
        name(duty.toneOf(DutyKind.evening).chart, 24),
      ],
    );
  }
}

/// Me and whoever comes.
class _TwoFaces extends StatelessWidget {
  const _TwoFaces();

  static const _face = 28.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 2 * _face - 8,
    height: _face,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          right: 0,
          child: FriendFace.icon(Icons.person_rounded, size: _face),
        ),
        Container(
          foregroundDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: context.colors.surface,
              width: 2,
              strokeAlign: BorderSide.strokeAlignOutside,
            ),
          ),
          child: const FriendFace.me(size: _face),
        ),
      ],
    ),
  );
}
