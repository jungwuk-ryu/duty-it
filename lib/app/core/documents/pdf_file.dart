import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Writes a PDF, one object after the other.
class PdfFile {
  PdfFile() {
    _write('%PDF-1.7\n');
    // Four letters that no text has, for programs that would take it for one.
    _bytes.add(const [0x25, 0xE2, 0xE3, 0xCF, 0xD3, 0x0A]);
  }

  final _bytes = BytesBuilder();

  /// Where each object begins; null while it is only promised.
  final _places = <int?>[];

  void _write(String text) => _bytes.add(latin1.encode(text));

  /// A number for an object that others name before it is written.
  int promise() {
    _places.add(null);
    return _places.length;
  }

  /// Writes the object [id]. With [stream] its [entries] tell about that.
  void keep(int id, String entries, {Uint8List? stream}) {
    assert(_places[id - 1] == null, 'Written before');
    _places[id - 1] = _bytes.length;
    if (stream == null) {
      _write('$id 0 obj\n<<$entries>>\nendobj\n');
      return;
    }
    final packed = zlib.encode(stream);
    _write(
      '$id 0 obj\n<<$entries/Filter/FlateDecode/Length ${packed.length}>>\n'
      'stream\n',
    );
    _bytes.add(packed);
    _write('\nendstream\nendobj\n');
  }

  int add(String entries, {Uint8List? stream}) {
    final id = promise();
    keep(id, entries, stream: stream);
    return id;
  }

  /// The whole file, once everything that was promised is there.
  Uint8List close({required int root, required int info}) {
    final start = _bytes.length;
    final id = md5.convert(_bytes.toBytes());
    _write('xref\n0 ${_places.length + 1}\n0000000000 65535 f \n');
    for (final place in _places) {
      _write('${place!.toString().padLeft(10, '0')} 00000 n \n');
    }
    _write(
      'trailer\n<</Size ${_places.length + 1}/Root $root 0 R/Info $info 0 R'
      '/ID[<$id><$id>]>>\nstartxref\n$start\n%%EOF\n',
    );
    return _bytes.takeBytes();
  }

  /// Letters of any language, as they are written in the entries of an object.
  static String text(String text) => '<FEFF${hexOf(text)}>';

  static String hexOf(String text) =>
      text.codeUnits.map((unit) => hex(unit, 4)).join();

  static String hex(int number, int digits) =>
      number.toRadixString(16).toUpperCase().padLeft(digits, '0');

  /// A length, as short as it can be written.
  static String length(double length) {
    final text = length.toStringAsFixed(2);
    return text.endsWith('.00') ? text.substring(0, text.length - 3) : text;
  }
}
