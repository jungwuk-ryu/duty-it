import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:flutter/material.dart';

/// Holds on to a picture for as long as it is on screen, whoever else lets go
/// of it meanwhile.
class HeldImage extends StatefulWidget {
  const HeldImage({super.key, required this.image, required this.builder});

  final ui.Image image;
  final Widget Function(BuildContext context, ui.Image image) builder;

  @override
  State<HeldImage> createState() => _HeldImageState();
}

class _HeldImageState extends State<HeldImage> {
  late ui.Image _image = widget.image.clone();

  @override
  void didUpdateWidget(HeldImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image == widget.image || widget.image.isCloneOf(_image)) {
      return;
    }
    final before = _image;
    _image = widget.image.clone();
    // It is painted with this frame for the last time.
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _image);
}

/// A part cut out of a picture of a calendar, such as the mark of a day.
class CapturePiece extends StatelessWidget {
  const CapturePiece({
    super.key,
    required this.image,
    required this.box,
    this.ground,
    this.width = CaptureImage.captureWidth,
    this.margin = 0,
    this.radius = 10,
    this.isFramed = true,
  });

  /// Null leaves only the ground.
  final ui.Image? image;

  /// Where the reader found it.
  final CaptureBox box;

  /// The colour of the calendar around it. Null for that of the page.
  final CaptureColor? ground;

  /// How wide the picture was then.
  final int width;

  /// Kept free around it.
  final double margin;
  final double radius;

  /// Whether it has a line around it.
  final bool isFramed;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: isFramed ? Border.all(color: context.colors.border) : null,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: ColoredBox(
        color: ground?.toColor() ?? context.colors.surface,
        child: switch (image) {
          null => const SizedBox.expand(),
          final image => HeldImage(
            image: image,
            builder: (context, image) => CustomPaint(
              size: Size.infinite,
              painter: _PiecePainter(image, box, width, margin),
            ),
          ),
        },
      ),
    ),
  );
}

extension on CaptureColor {
  Color toColor() => Color.fromARGB(
    255,
    red.round().clamp(0, 255),
    green.round().clamp(0, 255),
    blue.round().clamp(0, 255),
  );
}

class _PiecePainter extends CustomPainter {
  const _PiecePainter(this.image, this.box, this.width, this.margin);

  final ui.Image image;
  final CaptureBox box;
  final int width;
  final double margin;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(
      (size.width - margin * 2) / box.width,
      (size.height - margin * 2) / box.height,
    );
    if (scale <= 0) return;
    // The edges of a mark run out a little beyond where it was found.
    final bleed = margin == 0 ? 0 : math.min(3, margin / scale);
    final part = Rect.fromLTRB(
      (box.left - bleed).toDouble(),
      (box.top - bleed).toDouble(),
      (box.right + bleed).toDouble(),
      (box.bottom + bleed).toDouble(),
    );
    final pixels = image.width / width;
    canvas.drawImageRect(
      image,
      Rect.fromLTRB(
        part.left * pixels,
        part.top * pixels,
        part.right * pixels,
        part.bottom * pixels,
      ),
      Rect.fromCenter(
        center: size.center(Offset.zero),
        width: part.width * scale,
        height: part.height * scale,
      ),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_PiecePainter oldDelegate) =>
      image != oldDelegate.image ||
      box != oldDelegate.box ||
      width != oldDelegate.width ||
      margin != oldDelegate.margin;
}
