import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:flutter_test/flutter_test.dart';

/// Rows of 40 pixels, with what stands in each: a text and where it begins.
/// A letter takes 20 pixels.
TableNames _read(
  List<List<(String, int)>> rows, {
  Set<String> blurred = const {},
  Set<String> known = const {},
}) => TableNames.of(
  [
    for (final (row, texts) in rows.indexed)
      for (final (text, left) in texts)
        FoundText(
          text,
          CaptureBox(
            left,
            row * 40 + 8,
            left + text.length * 20,
            row * 40 + 32,
          ),
          isSure: !blurred.contains(text),
        ),
  ],
  [
    for (var row = 0; row < rows.length; row++)
      CaptureBox(0, row * 40, 300, row * 40 + 40),
  ],
  known: known,
);

List<String?> _names(TableNames read) => [
  for (final name in read.names) name?.name,
];

void main() {
  test('finds the name among what else stands beside a row', () {
    final read = _read([
      [('1', 0), ('책임', 30), ('강예린', 100), ('20231', 200)],
      [('2', 0), ('간호사', 30), ('박서윤', 100), ('20244', 200)],
      [('3', 0), ('간호사', 30), ('서은수', 100), ('20251', 200)],
    ]);
    expect(_names(read), ['강예린', '박서윤', '서은수']);
    expect(read.names.every((name) => name!.isSure), isTrue);
    expect(read.column, (left: 100, right: 160));
  });

  test('takes the column in which everybody is called something else', () {
    // `가팀` could be somebody's name, but not that of everyone.
    final read = _read([
      [('가온팀', 10), ('강예린', 100)],
      [('가온팀', 10), ('박서윤', 100)],
      [('나루팀', 10), ('서은수', 100)],
      [('나루팀', 10), ('정하람', 100)],
    ]);
    expect(_names(read), ['강예린', '박서윤', '서은수', '정하람']);
  });

  test('reads a name in one line with what is beside it', () {
    final read = _read([
      [('책임 강예린 20231', 10)],
      [('간호사 박서윤 20244', 10)],
      [('간호사 서은수 20251', 10)],
    ]);
    expect(_names(read), ['강예린', '박서윤', '서은수']);
  });

  test('puts syllables with spaces between them together', () {
    final read = _read([
      [('강 예 린', 60)],
      [('이 준', 80)],
      [('서은수', 80)],
    ]);
    expect(_names(read), ['강예린', '이준', '서은수']);
  });

  test('keeps the letter that tells two of the same name apart', () {
    final read = _read([
      [('김하린A', 80)],
      [('김하린b', 80)],
      [('남궁민수', 80)],
    ]);
    expect(_names(read), ['김하린A', '김하린B', '남궁민수']);
  });

  test('leaves rows without a name out', () {
    final read = _read([
      [('강예린', 80)],
      [],
      [('합계', 80)],
      [('D', 80)],
      [('박서윤', 80)],
    ]);
    expect(_names(read), ['강예린', null, null, null, '박서윤']);
  });

  test('says where a name may be another one', () {
    final read = _read(
      [
        [('강예린', 80)],
        [('박서윤', 80)],
        // Nobody is called so: the first letter is misread or cut off.
        [('잠지서', 80)],
        [('은수', 80)],
      ],
      blurred: {'박서윤'},
    );
    expect(
      [for (final name in read.names) name!.isSure],
      [true, false, false, false],
    );
  });

  test('is sure of a name that is known, however blurred', () {
    final read = _read(
      [
        [('강예린', 80)],
        [('박서윤', 80)],
      ],
      blurred: {'박서윤', '강예린'},
      known: {'박서윤'},
    );
    expect([for (final name in read.names) name!.isSure], [false, true]);
  });

  test('finds none where nothing was read', () {
    final read = _read([[], []]);
    expect(read.names, [null, null]);
    expect(read.column, isNull);
  });

  test('knows names that are easily taken for each other', () {
    expect(TableNames.areAlike('진선희', '진선회'), isTrue);
    expect(TableNames.areAlike('장지서', '잠지서'), isTrue);
    expect(TableNames.areAlike('엄지수', '업지수'), isTrue);
    expect(TableNames.areAlike('강예린', '강예린'), isTrue);
    expect(TableNames.areAlike('강예린', '박서윤'), isFalse);
    expect(TableNames.areAlike('강예린', '강예'), isFalse);
    expect(TableNames.areAlike('', ''), isFalse);
  });
}
