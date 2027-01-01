import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:flutter/material.dart';

/// Between two lines of a card about the diary.
class DiaryDivider extends StatelessWidget {
  const DiaryDivider({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 16),
    child: RecordDivider(space: 0),
  );
}
