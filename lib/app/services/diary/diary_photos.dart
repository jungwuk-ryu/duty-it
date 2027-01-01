import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/services/pictures/picture_files.dart';
import 'package:get/get.dart';

/// The photos on the pages of the diary. Only a small square of each is kept,
/// by the hash of its file.
class DiaryPhotos {
  DiaryPhotos({PictureFiles? files})
    : _files = files ?? PictureFolder('diaryPhotos');

  final PictureFiles _files;

  /// Goes up with each photo that can be shown from now on.
  final revision = 0.obs;

  final _ready = <String, ui.Image>{};
  final _asked = <String>{};

  /// None is made larger, and one that claims to be is not taken at its word.
  static const _largest = 512;

  /// The photo of [hash]. Null while it is not here: it is looked for then, and
  /// [revision] tells when it has come.
  ui.Image? find(String hash) {
    final ready = _ready[hash];
    if (ready == null && _asked.add(hash)) unawaited(_bring(hash));
    return ready;
  }

  Future<void> _bring(String hash) async {
    try {
      final file = await _files.read(hash);
      if (file != null) await _show(hash, file);
    } catch (error, stack) {
      // Which one it was is nobody's business.
      unawaited(
        reportError('Diary photo unreadable (${error.runtimeType})', stack),
      );
    }
  }

  Future<void> _show(String hash, Uint8List file) async {
    final codec = await ui.instantiateImageCodecWithSize(
      await ui.ImmutableBuffer.fromUint8List(file),
      getTargetSize: (width, height) => width <= _largest && height <= _largest
          ? const ui.TargetImageSize()
          : width > height
          ? const ui.TargetImageSize(width: _largest)
          : const ui.TargetImageSize(height: _largest),
    );
    _ready[hash] = (await codec.getNextFrame()).image;
    codec.dispose();
    revision.value++;
  }

  static String hashOf(Uint8List file) => sha256.convert(file).toString();

  /// Keeps [file] and returns its hash, for a page to name it by. Throws where
  /// the phone has no room for it.
  Future<String> keep(Uint8List file) async {
    final hash = hashOf(file);
    await _files.write(hash, file);
    if (!_ready.containsKey(hash)) await _show(hash, file);
    return hash;
  }

  /// Keeps the photo of [hash] that came from another phone. It is made ready
  /// only where somebody has looked for it: there may be hundreds.
  Future<void> bring(String hash, Uint8List file) async {
    await _files.write(hash, file);
    if (_asked.contains(hash) && !_ready.containsKey(hash)) {
      await _show(hash, file);
    }
  }

  Future<bool> has(String hash) => _files.has(hash);

  /// The file of [hash], to be locked.
  Future<Uint8List?> read(String hash) => _files.read(hash);

  /// Leaves only the photos of [hashes] on this phone.
  Future<void> keepOnly(Set<String> hashes) async {
    try {
      await _files.keepOnly(hashes);
    } catch (error, stack) {
      unawaited(
        reportError('Old diary photos stay (${error.runtimeType})', stack),
      );
    }
  }
}
