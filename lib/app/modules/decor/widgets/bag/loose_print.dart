import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:flutter/services.dart';

/// A sticker as it lies in a bag: cut out with a white border, unless somebody
/// made it themselves and said what is around it.
class LoosePrint {
  LoosePrint._(this.face, this.shade);

  final ui.Image face;

  /// What it throws on those beneath it, with [_blur] around it.
  final ui.Image shade;

  static const _border = 2.4;
  static const _blur = 5.0;

  /// A living one is out and about in there.
  static const _pose = ItemPose.free;

  /// How large [item] is with its border, at [unit] to one of its shape.
  static ui.Size sizeOf(DecorItem item, double unit) {
    final shape = item.shape(_pose);
    final around = item is OwnItem ? 0 : 2 * _border;
    return ui.Size(shape.width * unit + around, shape.height * unit + around);
  }

  static Future<LoosePrint> of(
    DecorItem item, {
    required double unit,
    required double pixelRatio,
    required bool isNight,
  }) async {
    final size = sizeOf(item, unit);
    final picture = switch (item) {
      OwnItem(:final picture?) => picture.image.clone(),
      OwnItem() => throw StateError('no picture of ${item.look}'),
      final PackItem item => await _open(item.picture(_pose, isNight: isNight)),
    };
    final border = item is OwnItem ? 0.0 : _border;
    final place = (ui.Offset.zero & size).deflate(border);
    final from =
        ui.Offset.zero &
        ui.Size(picture.width.toDouble(), picture.height.toDouble());
    final quality = picture.width <= 64 && picture.height <= 64
        ? ui.FilterQuality.none
        : ui.FilterQuality.medium;
    ui.Paint inOne(ui.Color color) => ui.Paint()
      ..filterQuality = ui.FilterQuality.medium
      ..colorFilter = ui.ColorFilter.mode(color, ui.BlendMode.srcIn);

    Future<ui.Image> draw(
      ui.Size size,
      double ratio,
      void Function(ui.Canvas canvas) draw,
    ) async {
      final recorder = ui.PictureRecorder();
      draw(ui.Canvas(recorder)..scale(ratio));
      final drawn = recorder.endRecording();
      final image = await drawn.toImage(
        (size.width * ratio).ceil(),
        (size.height * ratio).ceil(),
      );
      drawn.dispose();
      return image;
    }

    try {
      final face = await draw(size, pixelRatio, (canvas) {
        if (border > 0) {
          final white = inOne(const ui.Color(0xFFFFFFFF));
          for (var i = 0; i < 20; i++) {
            final way = ui.Offset.fromDirection(i * math.pi / 10, border - .2);
            canvas.drawImageRect(picture, from, place.shift(way), white);
          }
        }
        canvas.drawImageRect(
          picture,
          from,
          place,
          ui.Paint()..filterQuality = quality,
        );
      });
      final wide = size + const ui.Offset(2 * _blur, 2 * _blur);
      final shade = await draw(wide, 1, (canvas) {
        canvas
          ..saveLayer(
            ui.Offset.zero & wide,
            ui.Paint()
              ..imageFilter = ui.ImageFilter.blur(
                sigmaX: 2.2,
                sigmaY: 2.2,
                tileMode: ui.TileMode.decal,
              ),
          )
          ..drawImageRect(
            face,
            ui.Offset.zero &
                ui.Size(face.width.toDouble(), face.height.toDouble()),
            const ui.Offset(_blur, _blur) & size,
            inOne(const ui.Color(0xFF1B1E3A)),
          )
          ..restore();
      });
      return LoosePrint._(face, shade);
    } finally {
      picture.dispose();
    }
  }

  static Future<ui.Image> _open(String path) async {
    final buffer = await rootBundle.loadBuffer(path);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  void dispose() {
    face.dispose();
    shade.dispose();
  }

  /// Draws it with its middle at [at].
  void paint(
    ui.Canvas canvas,
    ui.Offset at, {
    required ui.Size size,
    required double turn,
    required double dark,
  }) {
    void one(ui.Image image, double around, ui.Paint paint) =>
        canvas.drawImageRect(
          image,
          ui.Offset.zero &
              ui.Size(image.width.toDouble(), image.height.toDouble()),
          ui.Rect.fromCenter(
            center: ui.Offset.zero,
            width: size.width + 2 * around,
            height: size.height + 2 * around,
          ),
          paint,
        );
    canvas
      ..save()
      // The light comes from above, however it lies.
      ..translate(at.dx, at.dy + 2)
      ..rotate(turn);
    one(
      shade,
      _blur,
      ui.Paint()
        ..filterQuality = ui.FilterQuality.low
        ..color = ui.Color.fromRGBO(0, 0, 0, dark),
    );
    canvas
      ..restore()
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    one(face, 0, ui.Paint()..filterQuality = ui.FilterQuality.medium);
    canvas.restore();
  }
}
