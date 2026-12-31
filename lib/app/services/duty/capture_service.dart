import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/capture/capture_glyphs.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/services/duty/text_reader.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/foundation.dart';

/// Reads months off pictures of calendars and rosters. All of it happens on
/// this phone: a picture is opened, read and forgotten, and nothing of it is
/// sent anywhere.
class CaptureService {
  CaptureService({List<String?>? fonts, this._texts = const TextReader()})
    : _fonts = fonts ?? _usualFonts;

  /// Null is whatever font the phone itself writes with.
  final List<String?> _fonts;

  /// Reads what is in none of them.
  final TextReader _texts;

  /// How long that may take. Without it people are asked instead.
  static const _patience = Duration(seconds: 5);

  static List<String?> get _usualFonts => [
    FontFamily.pretendard,
    null,
    if (defaultTargetPlatform == TargetPlatform.iOS) ...[
      'Helvetica Neue',
      'Arial',
    ] else ...[
      'Roboto',
      'sans-serif',
    ],
  ];

  (Set<String>, Future<CaptureGlyphs>)? _glyphs;

  /// [encoded] as it is shown: no larger than the reader takes it, whose boxes
  /// are on a picture [CaptureImage.captureWidth] wide. Throws where it is no
  /// picture.
  Future<ui.Image> open(Uint8List encoded) =>
      _decode(encoded, CaptureImage.captureWidth);

  /// What [encoded], a PNG, a JPEG or whatever else the phone can open, says.
  /// Null where no calendar is found on it. Throws where it is no picture.
  Future<CaptureReading?> read(
    Uint8List encoded, {
    required List<CaptureMeaning> meanings,
    required DateTime now,
  }) async {
    // The reader makes it smaller itself, but a photo need not be opened whole
    // for that.
    final (pixels, width, height) = await _open(
      encoded,
      CaptureImage.captureWidth * 2,
    );
    final glyphs = await _glyphsFor(CaptureReader.wordsFor(meanings));
    final reading = await compute(
      (pixels) => CaptureReader(glyphs, meanings).read(
        CaptureImage.fit(pixels, width: width, height: height),
        now: now,
      ),
      pixels,
      debugLabel: 'capture',
    );
    if (reading == null || !reading.hasRiddles) return reading;
    final texts = await _texts
        .read(CaptureImage(pixels, width: width, height: height))
        .timeout(_patience, onTimeout: () => null);
    if (texts == null) return reading;
    return reading.explainedBy(
      texts,
      meanings,
      scale: width / CaptureImage.captureWidth,
    );
  }

  /// The roster of a ward on [encoded], a photo or a capture of one. Null where
  /// none is found on it. Throws where it is no picture.
  Future<WardTable?> readTable(
    Uint8List encoded, {
    required List<CaptureMeaning> meanings,
    required DateTime now,
  }) async {
    final (pixels, width, height) = await _open(encoded, WardTable.photoWidth);
    final inTeams = CaptureMeaning.inTeams(meanings);
    final glyphs = await _glyphsFor(WardTable.wordsFor(inTeams));
    return compute(
      (pixels) => WardTable.find(
        CaptureImage.fit(
          pixels,
          width: width,
          height: height,
          columns: WardTable.photoWidth,
        ),
        glyphs,
        inTeams,
        now: now,
      ),
      pixels,
      debugLabel: 'roster',
    );
  }

  /// A picture the reader made, to be shown.
  Future<ui.Image> show(CaptureImage picture) async {
    final descriptor = ui.ImageDescriptor.raw(
      await ui.ImmutableBuffer.fromUint8List(picture.bytes),
      width: picture.width,
      height: picture.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    codec.dispose();
    descriptor.dispose();
    return frame.image;
  }

  static Future<(Uint8List, int, int)> _open(
    Uint8List encoded,
    int mostWidth,
  ) async {
    final image = await _decode(encoded, mostWidth);
    final data = await image.toByteData();
    final (width, height) = (image.width, image.height);
    image.dispose();
    return (data!.buffer.asUint8List(), width, height);
  }

  static Future<ui.Image> _decode(Uint8List encoded, int mostWidth) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(encoded),
      getTargetSize: (width, _) =>
          ui.TargetImageSize(width: math.min(width, mostWidth)),
    );
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  /// The letters are drawn once, for as long as the words stay the same.
  Future<CaptureGlyphs> _glyphsFor(Set<String> words) {
    if (_glyphs case (final known, final glyphs) when setEquals(known, words)) {
      return glyphs;
    }
    final glyphs = _draw(words);
    _glyphs = (words, glyphs);
    return glyphs;
  }

  Future<CaptureGlyphs> _draw(Set<String> words) async {
    final sheets = <_GlyphSheet>[
      for (final font in _fonts)
        for (final weight in const [ui.FontWeight.w400, ui.FontWeight.w700])
          await _GlyphSheet.draw(words, font, weight),
    ];
    return compute(
      (sheets) {
        final masks = <String, List<GlyphMask>>{};
        for (final sheet in sheets) {
          sheet.cutInto(masks);
        }
        return CaptureGlyphs(masks);
      },
      sheets,
      debugLabel: 'glyphs',
    );
  }
}

/// Words drawn next to each other, and where each one is.
class _GlyphSheet {
  const _GlyphSheet(this.pixels, this.places);

  static Future<_GlyphSheet> draw(
    Set<String> words,
    String? font,
    ui.FontWeight weight,
  ) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final places = <String, (int, int, int, int)>{};
    var x = 0;
    var y = 0;
    for (final word in words) {
      final builder =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(
                fontFamily: font,
                fontWeight: weight,
                fontSize: _size,
                textDirection: ui.TextDirection.ltr,
              ),
            )
            ..pushStyle(
              ui.TextStyle(color: const ui.Color(0xFFFFFFFF), fontFamily: font),
            )
            ..addText(word);
      final paragraph = builder.build()
        ..layout(const ui.ParagraphConstraints(width: double.infinity));
      final width = paragraph.maxIntrinsicWidth.ceil() + _gap * 2;
      if (x + width > _width) {
        x = 0;
        y += _rowHeight;
      }
      canvas.drawParagraph(
        paragraph,
        ui.Offset(
          (x + _gap).toDouble(),
          y + (_rowHeight - paragraph.height) / 2,
        ),
      );
      paragraph.dispose();
      places[word] = (x, y, x + width, y + _rowHeight);
      x += width;
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(_width, y + _rowHeight);
    picture.dispose();
    final data = await image.toByteData();
    image.dispose();
    return _GlyphSheet(data!.buffer.asUint8List(), places);
  }

  /// Large enough that the edges of the letters are clear.
  static const _size = 44.0;
  static const _width = 1024;
  static const _rowHeight = 80;
  static const _gap = 6;

  final Uint8List pixels;
  final Map<String, (int, int, int, int)> places;

  void cutInto(Map<String, List<GlyphMask>> masks) {
    for (final MapEntry(key: word, value: (left, top, right, bottom))
        in places.entries) {
      final mask = GlyphMask.cut(
        pixels,
        stride: _width,
        left: left,
        top: top,
        right: right,
        bottom: bottom,
      );
      if (mask != null) (masks[word] ??= []).add(mask);
    }
  }
}
