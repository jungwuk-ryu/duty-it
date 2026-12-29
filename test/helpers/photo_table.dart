import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/pictures/cut_mask.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/thing_choice.dart';
import 'package:duty_it/app/services/pictures/thing_finder.dart';

/// A small photo of a table with things on it.
abstract final class PhotoTable {
  static const width = 120;
  static const height = 160;

  static const _things = [
    ('방석', ui.Rect.fromLTRB(10, 80, 70, 130), ui.Color(0xFF3050C0)),
    ('고양이', ui.Rect.fromLTRB(20, 50, 56, 90), ui.Color(0xFFE09030)),
    ('컵', ui.Rect.fromLTRB(86, 90, 110, 130), ui.Color(0xFFD02040)),
  ];

  /// The photo as a file.
  static Future<Uint8List> photo() async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..drawColor(const ui.Color(0xFFF2EEE6), ui.BlendMode.src);
    for (final (_, place, color) in _things) {
      canvas.drawOval(place, ui.Paint()..color = color);
    }
    final image = await recorder.endRecording().toImage(width, height);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  /// What a phone finds on it, largest first.
  static List<FoundThing> found() => [
    for (final (name, place, _) in _things)
      FoundThing(
        CutMask(
          Uint8List.fromList([
            for (var y = 0; y < height; y++)
              for (var x = 0; x < width; x++)
                _isIn(place, x + .5, y + .5) ? 255 : 0,
          ]),
          width: width,
          height: height,
        ),
        name: name,
      ),
  ];

  static bool _isIn(ui.Rect oval, double x, double y) {
    final dx = (x - oval.center.dx) / (oval.width / 2);
    final dy = (y - oval.center.dy) / (oval.height / 2);
    return dx * dx + dy * dy < 1;
  }
}

/// A phone that finds [things], or cannot look for any.
class FakeFinder implements ThingFinder {
  FakeFinder({this.things, this.paper = false});

  final List<FoundThing>? things;

  /// Null where it cannot tell.
  bool? paper;

  @override
  Future<bool> get canFind async => things != null;
  @override
  Future<List<FoundThing>?> find(Pixels photo) async => things;
  @override
  Future<bool?> isPaper(Pixels photo) async => paper;
}
