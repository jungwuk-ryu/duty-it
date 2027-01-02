import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';

/// A photo that comes out the way one from an instant camera does. While the
/// phone still looks at it, it is a shimmer under the milk of the film, and
/// once it is there to stay it clears up.
class DevelopingPhoto extends StatefulWidget {
  const DevelopingPhoto({
    super.key,
    required this.isLoading,
    required this.picked,
    required this.photo,
  });

  final bool isLoading;

  /// What is being looked at, as it was saved. Null until the phone has it.
  final Uint8List? picked;

  /// What is kept of it. Null where there is none yet.
  final Widget? photo;

  @override
  State<DevelopingPhoto> createState() => _DevelopingPhotoState();
}

class _DevelopingPhotoState extends State<DevelopingPhoto>
    with TickerProviderStateMixin {
  /// From milk to clear. It gets no further than [_half] before the photo is
  /// there.
  late final _clear = AnimationController(
    vsync: this,
    value: widget.isLoading ? 0 : 1,
  );

  /// The light that runs over it meanwhile.
  late final _light = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  static const _half = .5;

  /// What was picked last: it goes on clearing up where the one that is kept
  /// takes its place.
  Uint8List? _picked;

  bool get _stands => DuoMotion.durationOf(context) == Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _picked ??= widget.picked;
    if (widget.isLoading && !_light.isAnimating) _start();
  }

  @override
  void didUpdateWidget(DevelopingPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.picked case final picked?) _picked = picked;
    if (widget.isLoading == oldWidget.isLoading) return;
    if (widget.isLoading) {
      _picked = widget.picked;
      _clear.value = 0;
      _start();
    } else {
      _finish();
    }
  }

  void _start() {
    if (_stands) {
      _clear.value = _half;
      return;
    }
    _light.repeat();
    _clear.animateTo(
      _half,
      duration: const Duration(milliseconds: 2400),
      curve: Curves.easeOutCubic,
    );
  }

  void _finish() {
    if (_stands || widget.photo == null) {
      _clear.value = 1;
      _light.stop();
      return;
    }
    _clear
        .animateTo(
          1,
          duration: const Duration(milliseconds: 1000),
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(() {
          if (mounted && !widget.isLoading) _light.stop();
        });
  }

  @override
  void dispose() {
    _clear.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final shown = switch (_picked) {
      final picked? when widget.isLoading || photo == null => Image.memory(
        picked,
        fit: BoxFit.cover,
        // No larger than the square that is kept of it.
        cacheHeight: 216,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => const SizedBox.shrink(),
      ),
      _ when widget.isLoading => null,
      _ => photo,
    };
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, room) => AnimatedBuilder(
          animation: _clear,
          child: shown,
          builder: (context, shown) {
            final clear = _clear.value;
            if (clear == 1) return shown ?? const SizedBox.expand();
            return Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: _Film.paper),
                if (shown != null)
                  ImageFiltered(
                    imageFilter: ColorFilter.matrix(_washedOut(clear)),
                    child: ImageFiltered(
                      imageFilter: _blur(room.biggest.shortestSide, clear),
                      child: shown,
                    ),
                  ),
                CustomPaint(painter: _Film(_light, milk: 1 - clear)),
              ],
            );
          },
        ),
      ),
    );
  }

  static ui.ImageFilter _blur(double side, double clear) {
    final sigma = math.max(.01, side * .11 * (1 - clear));
    return ui.ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.clamp,
    );
  }

  /// Its colors come last.
  static List<double> _washedOut(double clear) {
    final color = Curves.easeIn.transform(clear);
    final gray = 1 - color;
    final (r, g, b) = (.2126 * gray, .7152 * gray, .0722 * gray);
    return [
      ...[r + color, g, b, 0, 0],
      ...[r, g + color, b, 0, 0],
      ...[r, g, b + color, 0, 0],
      ...[0, 0, 0, 1, 0],
    ];
  }
}

/// The milk over the picture, with the light that runs across it in the
/// colors of a soap bubble.
class _Film extends CustomPainter {
  const _Film(this.light, {required this.milk}) : super(repaint: light);

  final Animation<double> light;
  final double milk;

  static const paper = Color(0xFFF1EDE6);
  static const _tints = [
    Color(0xFFF7E9D7),
    Color(0xFFF3DCE2),
    Color(0xFFDCE4F7),
    Color(0xFFF1EDE6),
  ];
  static const _band = [
    Color(0x00FFFFFF),
    Color(0x59FFD9B0),
    Color(0x66FFC9DC),
    Color(0xE6FFFFFF),
    Color(0x66BFD4FF),
    Color(0x00FFFFFF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final turn = light.value * 2 * math.pi;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment(math.cos(turn), math.sin(turn)),
          end: Alignment(-math.cos(turn), -math.sin(turn)),
          colors: [
            for (final tint in _tints) tint.withValues(alpha: .86 * milk),
          ],
        ).createShader(rect),
    );
    // In from one corner and out at the other, with a rest in between.
    final run = Curves.easeInOutSine.transform(
      (light.value / .78).clamp(0.0, 1.0),
    );
    final reach = size.width + size.height;
    final width = size.shortestSide * .9;
    final at = -width + (reach + width) * run;
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            for (final color in _band)
              color.withValues(alpha: color.a * math.min(1, milk * 1.6)),
          ],
          stops: const [0, .28, .4, .52, .68, 1],
          transform: _Along(at, width, reach),
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Film oldDelegate) => oldDelegate.milk != milk;
}

/// Has a gradient take [width] of the way across from [at] on.
class _Along extends GradientTransform {
  const _Along(this.at, this.width, this.reach);

  final double at;
  final double width;
  final double reach;

  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final scale = width / reach;
    final shift = at / reach;
    return Matrix4.identity()
      ..translateByDouble(
        bounds.left + bounds.width * shift,
        bounds.top + bounds.height * shift,
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1, 1)
      ..translateByDouble(-bounds.left, -bounds.top, 0, 1);
  }
}
