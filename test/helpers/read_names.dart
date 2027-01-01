import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/table_names.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';

/// What a phone that reads would find beside the rows of [table]: one of
/// [names] each, null for nothing. Those in [blurred] it is not sure of.
List<FoundText> namesBeside(
  WardTable table,
  List<String?> names, {
  Set<String> blurred = const {},
}) => [
  for (final (row, name) in names.indexed)
    if (name != null)
      FoundText(
        name,
        CaptureBox(
          20,
          table.rows[row].box.top + 10,
          100,
          table.rows[row].box.bottom - 10,
        ),
        isSure: !blurred.contains(name),
      ),
];

/// Those as they are told apart.
TableNames namesOf(
  WardTable table,
  List<String?> names, {
  Set<String> blurred = const {},
}) => TableNames.of(namesBeside(table, names, blurred: blurred), [
  for (final row in table.rows) row.box,
]);
