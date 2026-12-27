import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/services/duty/capture_service.dart';
import 'package:duty_it/app/services/duty/picture_picker.dart';
import 'package:duty_it/app/services/duty/sign_memory.dart';

/// Picks as many pictures as [picks] says, one entry for each time it is asked.
/// Each picture is nothing but its number.
class FakePicker implements PicturePicker {
  FakePicker([this.picks = const [1]]);

  final List<int> picks;
  int asked = 0;
  bool forgot = false;

  @override
  Future<List<PictureLoader>> pick({int most = PicturePicker.most}) async {
    final count = picks[asked++];
    return [
      for (var index = 0; index < count; index++)
        () async => Uint8List.fromList([index]),
    ];
  }

  @override
  Future<void> forget() async => forgot = true;
}

/// Reads each picture as its entry in [readings]: null for one without a
/// calendar. A number not among them is no picture at all.
class FakeCaptures implements CaptureService {
  FakeCaptures(this.readings);

  List<CaptureReading?> readings;
  final opened = <ui.Image>[];

  @override
  Future<ui.Image> open(Uint8List encoded) async {
    if (encoded.single >= readings.length) throw const FormatException();
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(90, 190);
    picture.dispose();
    opened.add(image);
    return image;
  }

  @override
  Future<CaptureReading?> read(
    Uint8List encoded, {
    required List<CaptureMeaning> meanings,
    required DateTime now,
  }) async => readings[encoded.single];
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
