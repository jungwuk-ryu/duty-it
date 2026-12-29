import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Reads what the app's own PDFs say, sheet by sheet: the way another program
/// finds it, from the list of places at the end on.
class PdfText {
  PdfText(this.file) {
    final all = latin1.decode(file);
    final start = int.parse(
      RegExp(r'startxref\n(\d+)\n%%EOF\n$').firstMatch(all)![1]!,
    );
    final [_, count, ...places] = all
        .substring(start, all.indexOf('trailer', start))
        .trim()
        .split('\n');
    if (count != '0 ${places.length}') throw FormatException(count);
    for (final (i, place) in places.indexed.skip(1)) {
      final at = int.parse(place.substring(0, 10));
      if (!all.startsWith('$i 0 obj\n', at)) throw FormatException(place);
      _objects[i] = _object(all, at + '$i 0 obj\n'.length);
    }
    trailer = all.substring(all.indexOf('trailer', start));
  }

  final Uint8List file;
  late final String trailer;
  final _objects = <int, ({String entries, Uint8List? stream})>{};

  ({String entries, Uint8List? stream}) _object(String all, int at) {
    final end = all.indexOf('endobj', at);
    final streamAt = all.indexOf('stream\n', at);
    if (streamAt < 0 || streamAt > end) {
      return (entries: all.substring(at, end), stream: null);
    }
    final entries = all.substring(at, streamAt);
    final length = int.parse(RegExp(r'/Length (\d+)').firstMatch(entries)![1]!);
    final from = streamAt + 'stream\n'.length;
    if (!all.startsWith('\nendstream\nendobj\n', from + length)) {
      throw FormatException('Length of $entries');
    }
    return (
      entries: entries,
      stream: Uint8List.fromList(
        zlib.decode(Uint8List.sublistView(file, from, from + length)),
      ),
    );
  }

  Iterable<String> get entries => _objects.values.map((each) => each.entries);

  static List<int> _named(String entries, String name) => [
    for (final match in RegExp(
      r'(\d+) 0 R',
    ).allMatches(RegExp('/$name ?\\[?([^\\]/>]*)').firstMatch(entries)![1]!))
      int.parse(match[1]!),
  ];

  static String _letters(String hex) => String.fromCharCodes([
    for (var i = 0; i < hex.length; i += 4)
      int.parse(hex.substring(i, i + 4), radix: 16),
  ]);

  String get title => _letters(
    RegExp(r'/Title<FEFF([0-9A-F]*)>')
        .firstMatch(_objects[_named(trailer, 'Info').single]!.entries)![1]!,
  );

  Map<String, String> _lettersOf(int font) {
    final id = _named(_objects[font]!.entries, 'ToUnicode').single;
    return {
      for (final match in RegExp(
        '<([0-9A-F]{4})><([0-9A-F]+)>\n',
      ).allMatches(latin1.decode(_objects[id]!.stream!)))
        match[1]!: _letters(match[2]!),
    };
  }

  /// The lines of each sheet in the order they are written, with where they
  /// stand from its top left corner.
  late final List<List<({String text, double x, double y, double size})>>
  sheets = () {
    final root = _objects[_named(trailer, 'Root').single]!;
    final pages = _objects[_named(root.entries, 'Pages').single]!;
    return [
      for (final id in _named(pages.entries, 'Kids')) _sheet(_objects[id]!),
    ];
  }();

  List<({String text, double x, double y, double size})> _sheet(
    ({String entries, Uint8List? stream}) sheet,
  ) {
    final height = double.parse(
      RegExp(r'/MediaBox\[0 0 \S+ (\S+)\]').firstMatch(sheet.entries)![1]!,
    );
    final letters = {
      for (final match in RegExp(r'/(F\d) (\d+) 0 R').allMatches(sheet.entries))
        match[1]!: _lettersOf(int.parse(match[2]!)),
    };
    final content = latin1.decode(
      _objects[_named(sheet.entries, 'Contents').single]!.stream!,
    );
    return [
      for (final match in RegExp(
        r'BT /(F\d) (\S+) Tf (\S+) (\S+) Td <([0-9A-F]*)> Tj ET|'
        r'/ActualText<FEFF([0-9A-F]*)>',
      ).allMatches(content))
        if (match[6] case final hex?)
          (text: _letters(hex), x: 0, y: 0, size: 0)
        else
          (
            text: [
              for (var i = 0; i < match[5]!.length; i += 4)
                letters[match[1]]![match[5]!.substring(i, i + 4)]!,
            ].join(),
            x: double.parse(match[3]!),
            y: height - double.parse(match[4]!),
            size: double.parse(match[2]!),
          ),
    ];
  }

  /// All that stands on a sheet, one line under the other.
  String textOf(int sheet) => sheets[sheet].map((line) => line.text).join('\n');
}
