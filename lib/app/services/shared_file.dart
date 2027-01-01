import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hands a file that was made on this phone to its share sheet.
abstract final class SharedFile {
  /// Shares [content] as [name], which ends in the kind of file it is. Apps are
  /// offered it by its [type]. A tablet points at [origin].
  static Future<void> send(
    Uint8List content, {
    required String name,
    required String type,
    Rect? origin,
  }) async {
    // Only a file that is there already keeps its type on the way.
    final folder = await (await getTemporaryDirectory()).createTemp('shared');
    try {
      final file = File('${folder.path}/$name');
      await file.writeAsBytes(content);
      await Share.shareXFiles(
        [XFile(file.path, mimeType: type)],
        subject: name.substring(0, name.lastIndexOf('.')),
        sharePositionOrigin: origin,
      );
    } finally {
      // Whoever was chosen has a copy by now. None is to be left lying here.
      await folder.delete(recursive: true).catchError((_) => folder);
    }
  }
}
