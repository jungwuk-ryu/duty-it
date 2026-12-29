import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:duty_it/app/core/pictures/pixels.dart';
import 'package:duty_it/app/core/pictures/webp_writer.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/pictures/picture_files.dart';
import 'package:duty_it/app/services/pictures/picture_line.dart';

/// A picture of one colour, as an item made of a photo is kept.
Uint8List ownPicture(int rgb, {int width = 24, int height = 30}) {
  final pixels = Pixels.empty(width, height);
  for (var at = 0; at < pixels.bytes.length; at += 4) {
    pixels.bytes
      ..[at] = rgb >> 16 & 255
      ..[at + 1] = rgb >> 8 & 255
      ..[at + 2] = rgb & 255
      ..[at + 3] = 255;
  }
  return WebpWriter.write(pixels);
}

String hashOf(Uint8List file) => sha256.convert(file).toString();

/// The pictures on a phone.
class MemoryPictures implements PictureFiles {
  final files = <String, Uint8List>{};

  /// Whether there is no room left on the phone.
  bool isFull = false;

  /// What [keepOnly] was asked to leave.
  Set<String>? kept;

  @override
  Future<bool> has(String name) async => files.containsKey(name);

  @override
  Future<Uint8List?> read(String name) async => files[name];

  @override
  Future<void> write(String name, Uint8List file) async {
    if (isFull) throw StateError('full');
    files[name] = file;
  }

  @override
  Future<void> keepOnly(Set<String> names) async {
    kept = names;
    files.removeWhere((name, _) => !names.contains(name));
  }
}

/// The way to the pictures of the account that is signed in.
class FakePictureLine implements PictureLine {
  FakePictureLine({this.account = 'A'});

  @override
  String? account;

  /// By account and hash.
  final stored = <(String, String), Uint8List>{};

  /// What it says instead of doing as asked.
  DutySyncFailure? trouble;

  final sent = <String>[];
  final asked = <String>[];

  @override
  Future<DutySyncFailure?> send(String hash, Uint8List file) async {
    sent.add(hash);
    final account = this.account;
    if (account == null) return DutySyncFailure.signedOut;
    if (trouble != null) return trouble;
    stored[(account, hash)] = file;
    return null;
  }

  @override
  Future<({Uint8List? file, DutySyncFailure? failure})> fetch(
    String hash,
  ) async {
    asked.add(hash);
    if (trouble != null) return (file: null, failure: trouble);
    return (file: stored[(account!, hash)], failure: null);
  }
}
