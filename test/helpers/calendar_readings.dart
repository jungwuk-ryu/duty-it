import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/capture/capture_names.dart';
import 'package:duty_it/app/core/duty/capture/capture_patches.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';

/// A mark as it looks for [letter]: a colour of its own, the same each time.
MarkLook lookOf(String letter) {
  final code = letter.codeUnitAt(0);
  return MarkLook(
    kind: MarkKind.fill,
    color: CaptureColor(code * 37 % 256, code * 91 % 256, code * 151 % 256),
  );
}

/// What a picture of [month] says that shows a letter for each day, a dot for
/// none. A letter among [sure] explains itself; [hinted] ones look a little
/// like something.
CaptureReading readingOf(
  DateTime month,
  String letters, {
  bool isNamed = true,
  List<DateTime> others = const [],
  String sure = 'DENOVT',
  Map<String, String> hinted = const {},
  Set<int> unsure = const {},
}) {
  CaptureCell cellOf(int day) {
    final place = day - 1 + month.weekday % 7;
    final (left, top) = (place % 7 * 128, 200 + place ~/ 7 * 180);
    return CaptureCell(
      day,
      CaptureBox(left, top, left + 128, top + 180),
      baseline: top + 40,
    );
  }

  CaptureBox markBox(CaptureCell cell) => CaptureBox(
    cell.box.left + 20,
    cell.box.top + 60,
    cell.box.right - 20,
    cell.box.top + 100,
  );

  final kinds = [
    for (final letter in letters.split('').toSet())
      if (letter != '.') letter,
  ];
  CaptureMeaning meaningOf(String id) =>
      CaptureMeaning.usual.firstWhere((meaning) => meaning.typeId == id);
  return CaptureReading(
    area: const CaptureBox(0, 180, 896, 1300),
    length: letters.length,
    months: [month, ...others],
    isMonthWritten: isNamed,
    ground: CaptureColor.white,
    days: [
      for (final (index, letter) in letters.split('').indexed)
        if (cellOf(index + 1) case final cell)
          CaptureDay(
            cell,
            mark: letter == '.' ? null : kinds.indexOf(letter),
            box: letter == '.' ? null : markBox(cell),
            isUnsure: unsure.contains(index + 1),
          ),
    ],
    marks: [
      for (final kind in kinds)
        CaptureMark(
          days: [
            for (final (index, letter) in letters.split('').indexed)
              if (letter == kind) index + 1,
          ],
          look: lookOf(kind),
          box: markBox(cellOf(letters.indexOf(kind) + 1)),
          sample: letters.indexOf(kind) + 1,
        ),
    ],
    guesses: [
      for (final kind in kinds)
        if (hinted[kind] case final id?)
          CaptureGuess(meaningOf(id), id, score: .7, isSure: false)
        else if (sure.contains(kind))
          CaptureGuess(meaningOf(kind), kind, score: .95, isSure: true)
        else
          null,
    ],
  );
}
