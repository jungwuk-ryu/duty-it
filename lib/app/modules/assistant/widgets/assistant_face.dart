import 'dart:math' as math;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// How the assistant's face moves.
enum FaceMotion {
  /// Breathes, its head swaying a little: the assistant is there.
  idle,

  /// Tilts its head from side to side: the assistant is working.
  thinking,

  /// Holds still.
  still,
}

/// The assistant's mark: 콩이 with its glasses on, looking out of a round
/// window.
class AssistantFace extends StatefulWidget {
  const AssistantFace({
    super.key,
    this.size = 30,
    this.motion = FaceMotion.idle,
    this.halo = false,
  });

  final double size;
  final FaceMotion motion;

  /// A ring that grows out of the window and fades, calling for attention.
  final bool halo;

  static const _pose = ItemPose.study;
  static String get _picture => DecorItem.kong.picture(_pose, isNight: false);

  /// Reads the face ahead of time. It would otherwise be missing from its
  /// window in the first picture that shows it.
  static Future<void> prepare(BuildContext context) =>
      precacheImage(AssetImage(_picture), context);

  @override
  State<AssistantFace> createState() => _AssistantFaceState();
}

class _AssistantFaceState extends State<AssistantFace>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  bool _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(AssistantFace oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    _still =
        widget.motion == FaceMotion.still ||
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (_still) {
      if (_ticker.isActive) _ticker.stop();
      _time.value = 0;
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    _time.value = elapsed.inMicroseconds / 1e6;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  static double _sway(double t, double period) =>
      math.sin(2 * math.pi * t / period);

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final isThinking = widget.motion == FaceMotion.thinking;
    final shape = DecorItem.kong.shape(AssistantFace._pose);
    // Wider than the window, so that the face fills it and the book in its
    // hands stays below.
    final width = size * 1.06;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: widget.halo && !_still ? _HaloPainter(_time) : null,
          child: SizedBox.square(
            dimension: size,
            child: ClipOval(
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-.28, -.4),
                    radius: .95,
                    colors: [Color(0xFFFFDCD9), Color(0xFFFFB0AA)],
                  ),
                ),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: (size - width) / 2,
                      top: size * .262,
                      width: width,
                      height: width * shape.height / shape.width,
                      child: AnimatedBuilder(
                        animation: _time,
                        builder: (context, child) {
                          final t = _time.value;
                          return Transform(
                            alignment: Alignment.bottomCenter,
                            transform:
                                Matrix4.translationValues(
                                  0,
                                  size *
                                      .018 *
                                      (1 - math.cos(2 * math.pi * t / 3.6)),
                                  0,
                                )..rotateZ(
                                  isThinking
                                      ? .11 * _sway(t, 1.7)
                                      : .03 * _sway(t, 5.2),
                                ),
                            child: child,
                          );
                        },
                        child: Image.asset(
                          AssistantFace._picture,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                          gaplessPlayback: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter(this.time) : super(repaint: time);

  final ValueNotifier<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    const period = 2.8;
    final p = (time.value % period) / period;
    canvas.drawCircle(
      size.center(Offset.zero),
      size.shortestSide / 2 * (.85 + .95 * Curves.easeOut.transform(p)),
      Paint()..color = const Color(0xFFC63C33).withValues(alpha: .32 * (1 - p)),
    );
  }

  @override
  bool shouldRepaint(_HaloPainter oldDelegate) => false;
}

/// 콩이 over its book, hopping in: the face of the chat before anything is
/// asked. It gives way when it is touched.
class AssistantGreeter extends StatefulWidget {
  const AssistantGreeter({super.key, this.animate = true});

  final bool animate;

  static const height = 100.0;

  @override
  State<AssistantGreeter> createState() => _AssistantGreeterState();
}

class _AssistantGreeterState extends State<AssistantGreeter> {
  final _bounce = GlobalKey<ItemBounceState>();

  @override
  Widget build(BuildContext context) {
    const pose = ItemPose.study;
    final shape = DecorItem.kong.shape(pose);
    return ExcludeSemantics(
      child: GestureDetector(
        onTap: () => _bounce.currentState?.squish(),
        child: ItemBounce(
          key: _bounce,
          shape: shape,
          lands: widget.animate,
          child: ItemPicture(
            DecorItem.kong,
            pose: pose,
            unit: AssistantGreeter.height / shape.height,
            isNight: false,
          ),
        ),
      ),
    );
  }
}
