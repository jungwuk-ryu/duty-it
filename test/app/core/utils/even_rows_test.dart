import 'package:duty_it/app/core/utils/even_rows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('takes as few rows as there can be, and fills them evenly', () {
    expect(
      [for (var count = 0; count <= 10; count++) perRow(count, most: 4)],
      [1, 1, 2, 3, 4, 3, 3, 4, 4, 3, 4],
    );
    // Not three and one.
    expect(perRow(4, most: 3), 2);
    expect(perRow(7, most: 3), 3);
    expect(perRow(5, most: 1), 1);
  });
}
