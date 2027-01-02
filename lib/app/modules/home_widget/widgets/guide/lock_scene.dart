import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_face.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/guide_phone.dart';
import 'package:flutter/material.dart';

/// Putting a widget on a locked iPhone, as far as it has come [at] a moment.
/// Each step takes up one.
class LockScene extends StatelessWidget {
  const LockScene({
    super.key,
    required this.at,
    required this.name,
    required this.next,
    required this.week,
  });

  final double at;

  /// What the widget goes by among others.
  final String name;

  /// What can go under the clock.
  final Widget next;
  final Widget week;

  static const _slots = Rect.fromLTWH(20, 116, 176, 42);
  static const _button = Offset(41, 288);
  static const _sheetHeight = 156.0;

  static const _moves = <FingerMove>[
    (from: .14, to: .62, place: Offset(108, 214), down: .2, up: .58),
    (from: .8, to: .94, place: Offset(144, 304), down: .86, up: .92),
    (from: 1.3, to: 1.46, place: Offset(108, 137), down: 1.37, up: 1.43),
    (from: 1.74, to: 1.9, place: Offset(128, 236), down: 1.82, up: 1.88),
    (from: 2.2, to: 2.24, place: Offset(150, 250), down: 2.23, up: 9),
    (from: 2.38, to: 2.4, place: Offset(66, 250), down: 0, up: 2.39),
    (from: 2.5, to: 2.64, place: Offset(154, 264), down: 2.56, up: 2.62),
    (from: 3.24, to: 3.44, place: _button, down: 3.34, up: 3.42),
  ];

  @override
  Widget build(BuildContext context) {
    final small = during(at, .58, 1, .1);
    final edits = during(at, 1.04, 2.86, .1);
    final sheet = math.min(passed(at, 1.44, 1.6), 1 - passed(at, 2.62, 2.74));
    final picks = passed(at, 1.9, 2.04);
    final placed = passed(at, 2.66, 2.8);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Transform.scale(
            scale: 1 - .17 * small,
            alignment: const Alignment(0, -.6),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                color: AppColors.white.withValues(alpha: .1 * small),
              ),
              child: Stack(
                children: [
                  _clock(context, edits),
                  Positioned.fromRect(
                    rect: _slots.inflate(4),
                    child: _Frame(opacity: edits),
                  ),
                  Positioned.fromRect(
                    rect: _slots,
                    child: Opacity(
                      opacity: placed,
                      child: Transform.scale(
                        scale: .7 + .3 * placed,
                        child: FittedBox(
                          child: Row(spacing: 14, children: [next, week]),
                        ),
                      ),
                    ),
                  ),
                  ..._buttons(),
                ],
              ),
            ),
          ),
        ),
        if (small > 0)
          Positioned(
            left: 0,
            right: 0,
            top: 284,
            child: Opacity(
              opacity: small,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 5, 14, 6),
                  decoration: BoxDecoration(
                    color: at > .86
                        ? const Color(0x80FFFFFF)
                        : const Color(0x47FFFFFF),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '사용자화',
                    style: guideText(context, 11.5, color: AppColors.white),
                  ),
                ),
              ),
            ),
          ),
        if (sheet > 0)
          GuideSheet(
            open: sheet,
            height: _sheetHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  top: 8,
                  child: Opacity(
                    opacity: 1 - picks,
                    child: GuideAppRows(pressed: at > 1.84, count: 3),
                  ),
                ),
                Positioned.fill(
                  child: Opacity(
                    opacity: picks,
                    child: _choices(context, passed(at, 2.25, 2.39)),
                  ),
                ),
              ],
            ),
          ),
        GuideFinger(at: at, moves: _moves),
      ],
    );
  }

  Widget _clock(BuildContext context, double edits) => Positioned(
    left: 0,
    right: 0,
    top: 34,
    child: Column(
      children: [
        Text('금요일', style: guideText(context, 11, color: AppColors.white)),
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned.fill(left: -8, right: -8, child: _Frame(opacity: edits)),
            Text(
              '7:20',
              style: guideText(
                context,
                46,
                color: AppColors.white,
              ).copyWith(height: 1.15),
            ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _buttons() {
    final swapped = passed(at, 3.4, 3.56);
    Widget round(Widget child) => Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: Color(0x4D000000),
        shape: BoxShape.circle,
      ),
      child: child,
    );
    return [
      Positioned(
        left: _button.dx - 19,
        top: _button.dy - 19,
        child: Stack(
          alignment: Alignment.center,
          children: [
            round(
              Opacity(
                opacity: 1 - swapped,
                child: const Icon(
                  Icons.flashlight_on_rounded,
                  size: 18,
                  color: AppColors.white,
                ),
              ),
            ),
            if (swapped > 0)
              Transform.scale(
                scale: swapped,
                child: const AssistantFace(size: 34, motion: FaceMotion.still),
              ),
          ],
        ),
      ),
      Positioned(
        right: _button.dx - 19,
        top: _button.dy - 19,
        child: round(
          const Icon(
            Icons.photo_camera_rounded,
            size: 18,
            color: AppColors.white,
          ),
        ),
      ),
    ];
  }

  Widget _choices(BuildContext context, double page) => Column(
    children: [
      const SizedBox(height: 8, width: double.infinity),
      Text('듀잇', style: guideText(context, 12.5)),
      Expanded(
        child: ClipRect(
          child: Stack(
            alignment: Alignment.center,
            children: [
              const SizedBox(width: double.infinity),
              for (final (index, (label, widget)) in [
                (name, next),
                ('이번 주', week),
              ].indexed)
                Transform.translate(
                  offset: Offset((index - page) * 176, 0),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Container(
                        width: 132,
                        height: 58,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B3A68),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: FittedBox(child: widget),
                      ),
                      Text(
                        label,
                        style: guideText(
                          context,
                          10.5,
                          color: context.colors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
    ],
  );
}

/// Around what can be changed.
class _Frame extends StatelessWidget {
  const _Frame({required this.opacity});

  final double opacity;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.white.withValues(alpha: .08 * opacity),
      border: Border.all(
        color: AppColors.white.withValues(alpha: .6 * opacity),
      ),
      borderRadius: BorderRadius.circular(11),
    ),
  );
}
