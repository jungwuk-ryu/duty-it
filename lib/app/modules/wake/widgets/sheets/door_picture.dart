import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/shared_file.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// The code to put up by the door, as a picture to print. It says nothing of
/// anybody, and is the same for everyone.
abstract final class DoorPicture {
  static const text = 'DUIT-ALARM-DOOR';

  static const _size = Size(1080, 1350);
  static const _code = 780.0;

  static Future<void> share(BuildContext context) async {
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    try {
      await SharedFile.send(
        await draw(),
        name: '듀잇 현관 QR.png',
        type: 'image/png',
        origin: origin,
      );
    } catch (error, stack) {
      unawaited(reportError(error, stack));
      AppUtils.showSnackBar('그림을 만들지 못했어요. 다시 해 주세요');
    }
  }

  /// As a PNG.
  static Future<Uint8List> draw() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(Offset.zero & _size, Paint()..color = Colors.white);
    void write(String words, double top, double size, FontWeight weight) {
      final painter = TextPainter(
        text: TextSpan(
          text: words,
          style: TextStyle(
            color: QrPainter.ink,
            fontFamily: FontFamily.pretendard,
            fontSize: size,
            fontWeight: weight,
            letterSpacing: -size * .02,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter
        ..paint(canvas, Offset((_size.width - painter.width) / 2, top))
        ..dispose();
    }

    write('일어났다면 찍어 주세요', 112, 76, FontWeight.w800);
    canvas
      ..save()
      ..translate((_size.width - _code) / 2, 280);
    QrPainter(text).paint(canvas, const Size.square(_code));
    canvas.restore();
    write('듀잇 알람', 1130, 52, FontWeight.w600);

    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        _size.width.toInt(),
        _size.height.toInt(),
      );
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return bytes!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }
}
