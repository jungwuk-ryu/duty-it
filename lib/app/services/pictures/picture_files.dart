import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Where pictures lie on this phone, each under a name of its own.
abstract interface class PictureFiles {
  Future<bool> has(String name);

  /// Null where there is none of that name.
  Future<Uint8List?> read(String name);
  Future<void> write(String name, Uint8List file);

  /// Drops all but those in [names]. The ones written just now stay: what names
  /// them may be on its way.
  Future<void> keepOnly(Set<String> names);
}

/// Beside everything else the app keeps, so that they are in the phone's own
/// backup too.
class PictureFolder implements PictureFiles {
  PictureFolder(this.name, {Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationDocumentsDirectory;

  final String name;
  final Future<Directory> Function() _directory;
  late final _folder = _directory().then(
    (directory) => Directory('${directory.path}/$name'),
  );

  Future<File> _file(String name) async =>
      File('${(await _folder).path}/$name');

  @override
  Future<bool> has(String name) async => (await _file(name)).exists();

  @override
  Future<Uint8List?> read(String name) async {
    try {
      return await (await _file(name)).readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  @override
  Future<void> write(String name, Uint8List file) async {
    await (await _folder).create(recursive: true);
    // A half-written picture is never taken for a whole one.
    final draft = await _file('$name.tmp');
    await draft.writeAsBytes(file, flush: true);
    await draft.rename((await _file(name)).path);
  }

  @override
  Future<void> keepOnly(Set<String> names) async {
    final folder = await _folder;
    if (!await folder.exists()) return;
    final recent = DateTime.now().subtract(const Duration(days: 1));
    await for (final entry in folder.list()) {
      if (entry is! File || names.contains(entry.uri.pathSegments.last)) {
        continue;
      }
      if ((await entry.stat()).modified.isBefore(recent)) await entry.delete();
    }
  }
}
