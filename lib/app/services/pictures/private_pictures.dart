import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/item_maker.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/pictures/picture_files.dart';
import 'package:duty_it/app/services/pictures/picture_line.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';

/// The pictures that only their owner sees: the items somebody made of their
/// photos, and the one beside the day they count down to.
///
/// Each goes by the hash of its file, so it never changes. Like the records
/// that name them they are on this phone first, and the account passes them on
/// to the other ones.
class PrivatePictures extends GetxService {
  PrivatePictures({
    required this._files,
    required this._line,
    this._now = DateTime.now,
  });

  factory PrivatePictures.firebase() => PrivatePictures(
    files: PictureFolder('pictures'),
    line: PictureLine(
      api: Get.find<ApiClient>(),
      currentUid: () => FirebaseAuth.instance.currentUser?.uid,
    ),
  );

  final PictureFiles _files;
  final PictureLine _line;
  final DateTime Function() _now;

  /// Goes up with each picture that can be shown from now on.
  final revision = 0.obs;

  final _ready = <String, OwnPicture>{};

  /// Those on their way, and those that wait for one of them to be here: a
  /// hundred at once would hold up everything else.
  final _coming = <String>{};
  final _next = <String>{};
  static const _atOnce = 4;

  /// Since when one of the [_ready] has not been told of.
  Stopwatch? _untold;

  /// Nowhere to be found, as far as the account it was looked for in goes.
  final _missing = <(String? account, String hash)>{};

  /// To be asked for again once the server may answer.
  final _waiting = <String>{};
  Timer? _retry;
  int _failures = 0;

  /// None is made larger, and one that claims to be is not taken at its word.
  static const _largest = 512;

  @override
  void onClose() {
    _retry?.cancel();
    super.onClose();
  }

  /// The picture of [hash]. Null while it is not here: it is looked for then,
  /// and [revision] tells when it has come.
  OwnPicture? find(String hash) {
    final ready = _ready[hash];
    if (ready == null) unawaited(_bring(hash));
    return ready;
  }

  Future<void> _bring(String hash) async {
    final at = (_line.account, hash);
    if (isClosed ||
        _missing.contains(at) ||
        _waiting.contains(hash) ||
        _coming.contains(hash)) {
      return;
    }
    if (_coming.length >= _atOnce) {
      _next.add(hash);
      return;
    }
    _coming.add(hash);
    try {
      final file = await _files.read(hash) ?? await _fetch(hash);
      if (file != null) {
        await _show(hash, file);
      } else if (!_waiting.contains(hash)) {
        _missing.add(at);
      }
    } catch (error, stack) {
      _missing.add(at);
      unawaited(
        reportError('Picture unreadable (${error.runtimeType})', stack),
      );
    } finally {
      _coming.remove(hash);
      _tell();
      while (_next.isNotEmpty && _coming.length < _atOnce) {
        final next = _next.first;
        _next.remove(next);
        unawaited(_bring(next));
      }
    }
  }

  /// Everything that shows one of them is built again when it has come. So
  /// those that come close together are told of at once.
  void _tell() {
    final since = _untold;
    if (since == null || isClosed) return;
    final areMoreComing = _coming.isNotEmpty || _next.isNotEmpty;
    if (areMoreComing && since.elapsed < _together) return;
    _untold = null;
    revision.value++;
  }

  static const _together = Duration(milliseconds: 150);

  Future<Uint8List?> _fetch(String hash) async {
    if (_line.account == null) return null;
    final (:file, :failure) = await _line.fetch(hash);
    if (failure == DutySyncFailure.unreachable) {
      _waiting.add(hash);
      _planRetry();
      return null;
    }
    if (file == null || _hashOf(file) != hash) return null;
    _failures = 0;
    try {
      await _files.write(hash, file);
    } catch (_) {
      // The phone is full. It is fetched again next time.
    }
    return file;
  }

  void _planRetry() {
    if (isClosed || (_retry?.isActive ?? false)) return;
    _retry = Timer(Duration(seconds: 5 << (2 * _failures).clamp(0, 6)), () {
      _failures++;
      final hashes = {..._waiting};
      _waiting.clear();
      for (final hash in hashes) {
        unawaited(_bring(hash));
      }
    });
  }

  Future<void> _show(String hash, Uint8List file) async {
    _ready[hash] = await open(file);
    _untold ??= Stopwatch()..start();
  }

  /// [file] as it is to be seen on the calendar. Throws where it is no picture.
  static Future<OwnPicture> open(Uint8List file) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(file),
      getTargetSize: (width, height) => width <= _largest && height <= _largest
          ? const ui.TargetImageSize()
          : width > height
          ? const ui.TargetImageSize(width: _largest)
          : const ui.TargetImageSize(height: _largest),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final pixels = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    return (
      day: image,
      night: await _byNight(image),
      shape: ItemMaker.shapeOf(
        Pixels(
          pixels!.buffer.asUint8List(),
          width: image.width,
          height: image.height,
        ),
      ),
    );
  }

  /// Lit like the items of the app are by night: by the moon from the top left,
  /// and a little by the lamps below.
  static Future<ui.Image> _byNight(ui.Image image) async {
    final size = ui.Size(image.width.toDouble(), image.height.toDouble());
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawImage(image, ui.Offset.zero, ui.Paint())
      ..drawRect(
        ui.Offset.zero & size,
        ui.Paint()
          ..blendMode = ui.BlendMode.modulate
          ..shader = ui.Gradient.linear(
            ui.Offset.zero,
            ui.Offset(size.width, size.height * .7),
            const [
              ui.Color(0xFFA9A2E4),
              ui.Color(0xFFC7A6CC),
              ui.Color(0xFFFFB287),
            ],
            const [0, .55, 1],
          ),
      );
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(image.width, image.height);
    } finally {
      picture.dispose();
    }
  }

  static String _hashOf(Uint8List file) => sha256.convert(file).toString();

  /// Keeps a picture that was made just now. Returns its hash, for a record to
  /// name it by. Throws where the phone has no room for it.
  Future<String> keep(Uint8List file) async {
    final hash = _hashOf(file);
    await _files.write(hash, file);
    if (!_ready.containsKey(hash)) {
      await _show(hash, file);
      _untold = null;
      if (!isClosed) revision.value++;
    }
    return hash;
  }

  /// Leaves only the pictures of [hashes] on this phone.
  Future<void> keepOnly(Set<String> hashes) async {
    try {
      await _files.keepOnly(hashes);
    } catch (error, stack) {
      unawaited(reportError('Old pictures stay (${error.runtimeType})', stack));
    }
  }

  // ---------- For the account ----------

  final _sentAt = <(String? account, String hash), DateTime>{};

  /// What was sent a moment ago is there: a name is typed one letter at a time.
  static const _still = Duration(minutes: 10);

  /// Has the account take the picture of [hash], which goes before any record
  /// that names it. Null once it is there.
  Future<DutySyncFailure?> send(String hash) async {
    final at = (_line.account, hash);
    if (_sentAt[at] case final sentAt?
        when _now().difference(sentAt).abs() < _still) {
      return null;
    }
    final file = await _files.read(hash);
    // It came from another phone and went on from there.
    if (file == null) return null;
    final failure = await _line.send(hash, file);
    if (failure == null) _sentAt[at] = _now();
    return failure;
  }
}
