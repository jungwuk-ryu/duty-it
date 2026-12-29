import 'package:flutter/foundation.dart';

/// One line of a form: what is asked, and what was written. There is room for
/// so many [lines] at least.
typedef FormRow = ({String label, String text, int lines});

/// A form that is filled in, as it goes into a file: a heading, whose it is,
/// and the tables with what was written.
@immutable
class FormPaper {
  const FormPaper({
    required this.title,
    required this.owner,
    required this.tables,
  });

  final String title;

  /// Empty where nobody is named.
  final String owner;
  final List<List<FormRow>> tables;
}
