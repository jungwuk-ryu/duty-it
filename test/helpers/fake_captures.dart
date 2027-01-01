import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';
import 'package:duty_it/app/services/duty/text_reader.dart';

/// Picks as many pictures as [picks] says, one entry for each time it is asked.
/// Each picture is nothing but its number.
class FakePicker implements PicturePicker {
  FakePicker([
    this.picks = const [1],
    this.hasCamera = false,
    this.isRefused = false,
  ]);

  final List<int> picks;
  final bool hasCamera;

  /// Whether the camera is there, but not for this app.
  final bool isRefused;
  int asked = 0;
  int taken = 0;

  /// What each of the pictures holds, where that matters.
  Uint8List? file;

  /// How many could be picked the last time.
  int? most;
  bool forgot = false;

  @override
  Future<List<PictureLoader>> pick({int most = PicturePicker.most}) async {
    this.most = most;
    return _next();
  }

  @override
  Future<bool> get canTake async => hasCamera;

  @override
  Future<List<PictureLoader>> take() async {
    if (isRefused) throw const CameraRefused();
    taken++;
    return _next();
  }

  List<PictureLoader> _next() {
    final count = picks[asked++];
    return [
      for (var index = 0; index < count; index++)
        () async => file ?? Uint8List.fromList([index]),
    ];
  }

  @override
  Future<void> forget() async => forgot = true;
}

/// Reads each picture as its entry in [readings] or [tables]: null for one
/// without a calendar or a roster. A number not among the readings is no
/// picture at all.
class FakeCaptures implements CaptureService {
  FakeCaptures(this.readings, {this.tables = const []});

  List<CaptureReading?> readings;
  List<WardTable?> tables;
  final opened = <ui.Image>[];

  @override
  Future<ui.Image> open(Uint8List encoded) async {
    if (encoded.single >= readings.length) throw const FormatException();
    final image = _blank(90, 190);
    opened.add(image);
    return image;
  }

  @override
  Future<ui.Image> show(CaptureImage picture) async =>
      _blank(picture.width, picture.height);

  static ui.Image _blank(int width, int height) {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(width, height);
    picture.dispose();
    return image;
  }

  @override
  Future<CaptureReading?> read(
    Uint8List encoded, {
    required List<CaptureMeaning> meanings,
    required DateTime now,
  }) async => readings[encoded.single];

  @override
  Future<WardTable?> readTable(
    Uint8List encoded, {
    required List<CaptureMeaning> meanings,
    required DateTime now,
  }) async => tables.elementAtOrNull(encoded.single);
}

/// Finds [texts] on whatever picture it is given. Null for a phone that cannot
/// read.
class FakeTexts implements TextReader {
  FakeTexts([this.texts]);

  List<FoundText>? texts;

  @override
  Future<List<FoundText>?> read(CaptureImage picture) async => texts;
}

/// Remembers signs for as long as the test takes.
class FakeSignMemory implements SignMemory {
  KnownSigns known = const KnownSigns();

  @override
  Future<KnownSigns> recall() async => known;

  @override
  void learn(Iterable<(DutySign, SignAnswer)> lessons) =>
      known = known.learn(lessons);
}
