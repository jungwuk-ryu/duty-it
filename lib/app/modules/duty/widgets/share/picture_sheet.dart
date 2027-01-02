import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// What a picture for others is drawn on. It comes out the same whatever phone
/// it is made on, and however large the letters are there.
class PictureSheet extends StatelessWidget {
  const PictureSheet({super.key, this.theme, this.ground, required this.child});

  /// In place of the one around it.
  final ThemeData? theme;

  /// Behind the [child], in place of the page's own color.
  final Widget? ground;
  final Widget child;

  static const width = 390.0;

  /// The pixels to a point.
  static const _sharpness = 3.0;

  /// What is drawn inside of the [boundary] as a PNG.
  static Future<Uint8List> draw(RenderRepaintBoundary boundary) async {
    final image = await boundary.toImage(pixelRatio: _sharpness);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }

  @override
  Widget build(BuildContext context) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.noScaling, devicePixelRatio: _sharpness),
    child: Theme(
      data: theme ?? Theme.of(context),
      child: SizedBox(
        width: width,
        child: Material(
          type: MaterialType.transparency,
          child: Builder(
            builder: (context) => Stack(
              children: [
                Positioned.fill(
                  child: ground ?? ColoredBox(color: context.colors.canvas),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
