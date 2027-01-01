import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:flutter/material.dart';

/// The sign and the colors of a verdict on an event.
typedef EventFitLook = ({IconData icon, Color surface, Color ink});

extension EventFitKindLook on EventFitKind {
  EventFitLook lookIn(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return switch (this) {
      EventFitKind.free => (
        icon: Icons.event_available_rounded,
        surface: duty.okSurface,
        ink: duty.ok,
      ),
      EventFitKind.near => (
        icon: Icons.schedule_rounded,
        surface: colors.canvas,
        ink: colors.secondaryText,
      ),
      EventFitKind.clash => (
        icon: Icons.event_busy_rounded,
        surface: duty.warnSurface,
        ink: duty.warnSurfaceInk,
      ),
      EventFitKind.wished => (
        icon: Icons.favorite_rounded,
        surface: colors.accentSurface,
        ink: colors.accent,
      ),
      EventFitKind.open => (
        icon: Icons.event_note_rounded,
        surface: colors.canvas,
        ink: colors.secondaryText,
      ),
    };
  }
}

/// How an event goes with the duties, in a line of a list. The ones there is
/// time for stand out; the rest hold back.
class EventFitLine extends StatelessWidget {
  const EventFitLine(this.fit, {super.key});

  final EventFit fit;

  /// What a list says of [fit], null where nothing is worth it.
  static String? wordsOf(EventFit? fit) =>
      fit == null || fit.kind == EventFitKind.open
      ? null
      : fit.brief ?? fit.title;

  @override
  Widget build(BuildContext context) {
    final words = wordsOf(fit);
    if (words == null) return const SizedBox.shrink();
    final (:icon, :surface, :ink) = fit.kind.lookIn(context);
    return FitWords(
      words,
      icon: icon,
      ink: switch (fit.kind) {
        EventFitKind.free || EventFitKind.wished => ink,
        _ => context.colors.secondaryText,
      },
      surface: fit.kind == EventFitKind.free ? surface : null,
    );
  }
}

/// A few words on how something goes with the duties. With a [surface] they
/// stand out.
class FitWords extends StatelessWidget {
  const FitWords(
    this.words, {
    super.key,
    required this.icon,
    required this.ink,
    this.surface,
  });

  final String words;
  final IconData icon;
  final Color ink;
  final Color? surface;

  static const _size = 12.0;
  static const _lineHeight = 1.4;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final line = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // In the middle of the first line, however large that is.
        SizedBox(
          height: scaler.scale(_size) * _lineHeight,
          child: Icon(icon, size: math.min(scaler.scale(14), 20), color: ink),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            AppUtils.keepWords(words),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: ink,
              fontSize: _size,
              fontWeight: surface == null ? FontWeight.w600 : FontWeight.w700,
              letterSpacing: -.2,
              height: _lineHeight,
            ),
          ),
        ),
      ],
    );
    return surface == null
        ? line
        : Container(
            padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: line,
          );
  }
}
