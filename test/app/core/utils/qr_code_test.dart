import 'package:duty_it/app/core/utils/qr_code.dart';
import 'package:flutter_test/flutter_test.dart';

/// `https://www.dutyit.net`, as a reader of its own read it back.
const _known = '''
#######.###..#.##.#######
#.....#..#.#.#..#.#.....#
#.###.#..###...##.#.###.#
#.###.#.######..#.#.###.#
#.###.#.#.....###.#.###.#
#.....#.##......#.#.....#
#######.#.#.#.#.#.#######
........#..##..##........
#...#.###..#...#######..#
##.###..###.#.####..##.#.
###.###.#.#######..####..
........##.##..#..##..##.
##..####.###....###..####
#..##..##...######..#..#.
...#..#....##.##...####..
....##..#.##..##..###.##.
########.#..#...#######..
........###..#.##...#....
#######.##....#.#.#.#....
#.....#..##.#...#...#####
#.###.#.####.##.#########
#.###.#..#..#.#...##..###
#.###.#...#####.###..#.#.
#.....#...##.#.#..######.
#######.#.#.##.#......###''';

String _drawing(QrCode code) => [
  for (var y = 0; y < code.size; y++)
    [for (var x = 0; x < code.size; x++) code.isDark(x, y) ? '#' : '.'].join(),
].join('\n');

void main() {
  test('draws what readers read', () {
    expect(_drawing(QrCode.of('https://www.dutyit.net')), _known);
  });

  test('is as small as the text allows', () {
    // How much fits into the versions 1 to 6 with a correction of 15 percent.
    for (final (length, size) in [
      (1, 21),
      (14, 21),
      (15, 25),
      (26, 25),
      (27, 29),
      (42, 29),
      (43, 33),
      // The address of a friend's link.
      (47, 33),
      (62, 33),
      (63, 37),
      (84, 37),
      (85, 41),
      (106, 41),
    ]) {
      expect(QrCode.of('a' * length).size, size, reason: '$length');
    }
  });

  test('has the same three corners whatever it says', () {
    for (final text in ['듀잇', 'https://www.dutyit.net/f/abc', 'a' * 106]) {
      final code = QrCode.of(text);
      final last = code.size - 7;
      for (final (left, top) in [(0, 0), (last, 0), (0, last)]) {
        for (var y = 0; y < 7; y++) {
          for (var x = 0; x < 7; x++) {
            final ring = [x, y, 6 - x, 6 - y].reduce((a, b) => a < b ? a : b);
            expect(code.isDark(left + x, top + y), ring != 1, reason: text);
          }
        }
      }
    }
  });

  test('takes no more than it can hold', () {
    expect(() => QrCode.of('a' * 107), throwsArgumentError);
    // Three bytes a letter.
    expect(() => QrCode.of('가' * 36), throwsArgumentError);
    expect(QrCode.of('가' * 35).size, 41);
  });
}
