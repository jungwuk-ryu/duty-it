import 'dart:async';

import 'package:duty_it/app/modules/duty/widgets/duty_sky.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The sky of a card fills the whole screen. While nothing else is in sight,
/// another page takes its place under it, and then the sky settles on the card
/// it has over there.
class SkyPassage extends StatefulWidget {
  const SkyPassage._({
    required this.sky,
    required this.from,
    required this.enter,
    required this.findGoal,
    required this.onEnd,
  });

  /// Plays over all of [overlay], from the card at [from]. [enter] brings the
  /// other page, and [findGoal] says where its card is once it is laid out.
  static Future<void> play(
    OverlayState overlay, {
    required DutySky sky,
    required SkyPlace from,
    required VoidCallback enter,
    required SkyPlace? Function() findGoal,
  }) {
    final end = Completer<void>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => SkyPassage._(
        sky: sky,
        from: from,
        enter: enter,
        findGoal: findGoal,
        onEnd: () {
          if (end.isCompleted) return;
          end.complete();
          entry.remove();
        },
      ),
    );
    overlay.insert(entry);
    return end.future;
  }

  final DutySky sky;
  final SkyPlace from;
  final VoidCallback enter;
  final SkyPlace? Function() findGoal;
  final VoidCallback onEnd;

  @override
  State<SkyPassage> createState() => _SkyPassageState();
}

class _SkyPassageState extends State<SkyPassage> with TickerProviderStateMixin {
  late final _rising = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );
  late final _settling = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 680),
  );

  static const _riseCurve = Cubic(.3, .75, .2, 1);
  static const _settleCurve = Cubic(.3, .7, .2, 1);

  SkyPlace? _goal;

  @override
  void initState() {
    super.initState();
    unawaited(_play());
  }

  Future<void> _play() async {
    try {
      await _rising.forward().orCancel;
      widget.enter();
      // The other page is built in this frame, and what follows from its size
      // in the next.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      _goal = widget.findGoal();
      await _settling.forward().orCancel;
      widget.onEnd();
    } on TickerCanceled {
      // The app started over in the meantime.
    }
  }

  @override
  void dispose() {
    _rising.dispose();
    _settling.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final whole = Offset.zero & MediaQuery.sizeOf(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_rising, _settling]),
      builder: (context, _) {
        final rise = _riseCurve.transform(_rising.value);
        final settle = _settleCurve.transform(_settling.value);
        final goal = _goal;
        final (rect, radius, fold) = settle == 0 || goal == null
            ? (
                Rect.lerp(widget.from.rect, whole, rise)!,
                widget.from.radius * (1 - rise),
                0.0,
              )
            : (
                Rect.lerp(whole, goal.rect, settle)!,
                goal.radius * settle,
                goal.isFolded ? settle : 0.0,
              );
        // It comes over its own card, whose words give way to it, and leaves
        // the other one to be read.
        final opacity = _settling.value > 0
            ? 1 - const Interval(.62, 1).transform(_settling.value)
            : const Interval(0, .3).transform(_rising.value);
        final covers = rise > .9 && settle < .1;
        final picture = AbsorbPointer(
          child: ExcludeSemantics(
            child: Opacity(
              opacity: opacity,
              child: CustomPaint(
                size: Size.infinite,
                painter: _PassagePainter(
                  sky: widget.sky,
                  rect: rect,
                  radius: radius,
                  fold: fold,
                ),
              ),
            ),
          ),
        );
        return covers
            ? AnnotatedRegion<SystemUiOverlayStyle>(
                value: widget.sky.isLight
                    ? SystemUiOverlayStyle.dark
                    : SystemUiOverlayStyle.light,
                child: picture,
              )
            : picture;
      },
    );
  }
}

class _PassagePainter extends CustomPainter {
  const _PassagePainter({
    required this.sky,
    required this.rect,
    required this.radius,
    required this.fold,
  });

  final DutySky sky;
  final Rect rect;
  final double radius;
  final double fold;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)))
      ..translate(rect.left, rect.top);
    DutySkyPainter(sky: sky, fold: fold).paint(canvas, rect.size);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PassagePainter oldDelegate) =>
      sky != oldDelegate.sky ||
      rect != oldDelegate.rect ||
      radius != oldDelegate.radius ||
      fold != oldDelegate.fold;
}
