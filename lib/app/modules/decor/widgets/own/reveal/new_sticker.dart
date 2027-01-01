import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/solid_image.dart';
import 'package:flutter/rendering.dart';

/// A sticker that was made just now, with all that is drawn of it while it
/// comes out of its pack.
class NewSticker {
  NewSticker._({
    required this.front,
    required this.light,
    required this.frosted,
    required this.hue,
  });

  final ui.Image front;

  /// Its shape in white, for the light on it.
  final ui.Image light;

  /// The sticker as it is seen through milky film, with some room around:
  /// [spread] times as large. It is its shadow as well.
  final ui.Image frosted;
  static const spread = 1.3;

  /// Which colour there is most of, as a hue; null for something grey.
  final double? hue;

  Size get size => Size(front.width.toDouble(), front.height.toDouble());

  /// One of a few large pixels shows them.
  ui.FilterQuality get quality => front.width <= 64 && front.height <= 64
      ? ui.FilterQuality.none
      : ui.FilterQuality.medium;

  static Future<NewSticker> of(ui.Image picture) async {
    final size = Size(picture.width.toDouble(), picture.height.toDouble());
    final light = solidImage(picture.width, picture.height, (canvas) {
      canvas.drawImage(
        picture,
        Offset.zero,
        Paint()
          ..colorFilter = const ColorFilter.mode(
            Color(0xFFFFFFFF),
            BlendMode.srcIn,
          ),
      );
    });
    final small = applyBoxFit(BoxFit.contain, size, const Size(224, 224));
    final seen = small.destination * spread;
    final frosted = solidImage(seen.width.ceil(), seen.height.ceil(), (canvas) {
      final all = Offset.zero & Size(seen.width, seen.height);
      canvas
        // All of it is blurred, or its edges would be drawn out.
        ..saveLayer(
          all,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: 5,
              sigmaY: 5,
              tileMode: TileMode.decal,
            ),
        )
        ..drawImageRect(
          picture,
          Offset.zero & size,
          Alignment.center.inscribe(small.destination, all),
          Paint()..filterQuality = FilterQuality.medium,
        )
        ..restore();
    });
    return NewSticker._(
      light: await light,
      frosted: await frosted,
      hue: await _hueOf(picture),
      // The one it was made of may be gone before this is.
      front: picture.clone(),
    );
  }

  static Future<double?> _hueOf(ui.Image picture) async {
    final data = await picture.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    final bytes = data!.buffer.asUint8List();
    var x = 0.0, y = 0.0, all = 0.0;
    for (var i = 0; i < bytes.length; i += 4 * 7) {
      if (bytes[i + 3] < 128) continue;
      final color = HSVColor.fromColor(
        Color.fromARGB(255, bytes[i], bytes[i + 1], bytes[i + 2]),
      );
      final weight = color.saturation * color.value;
      x += math.cos(color.hue * math.pi / 180) * weight;
      y += math.sin(color.hue * math.pi / 180) * weight;
      all++;
    }
    if (all == 0 || math.sqrt(x * x + y * y) < all * .10) return null;
    return math.atan2(y, x) * 180 / math.pi % 360;
  }

  /// Draws it [scale] times as large as [size], turned by [turn] and lying
  /// [spin] askew. It is [high] above what it throws its [shade] on, which
  /// keeps off it where it turns. Calls [over] to have something drawn on it.
  void paint(
    Canvas canvas, {
    required Offset center,
    required Size size,
    required double scale,
    required Offset turn,
    required double spin,
    required double high,
    required Color shade,
    void Function(Rect place)? over,
  }) {
    final place = Rect.fromCenter(
      center: Offset.zero,
      width: size.width,
      height: size.height,
    );
    canvas
      ..save()
      ..translate(
        center.dx - turn.dy * 26 * scale,
        center.dy + (20 * high + turn.dx * 26) * scale,
      )
      ..scale(scale * 1.01)
      ..drawImageRect(
        frosted,
        Offset.zero & Size(frosted.width.toDouble(), frosted.height.toDouble()),
        Rect.fromCenter(
          center: Offset.zero,
          width: place.width * spread,
          height: place.height * spread,
        ),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = ColorFilter.mode(shade, BlendMode.srcIn),
      )
      ..restore()
      ..save()
      ..translate(center.dx, center.dy)
      ..transform(
        (Matrix4.identity()
              ..setEntry(3, 2, .0011)
              ..rotateX(turn.dx)
              ..rotateY(turn.dy)
              ..rotateZ(spin)
              ..scaleByDouble(scale, scale, scale, 1))
            .storage,
      )
      ..drawImageRect(
        front,
        Offset.zero & this.size,
        place,
        Paint()..filterQuality = quality,
      );
    over?.call(place);
    canvas.restore();
  }

  void dispose() {
    front.dispose();
    light.dispose();
    frosted.dispose();
  }
}
