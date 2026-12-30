import 'package:duty_it/app/modules/diary/widgets/vault/vault_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';

/// Asks what becomes of the pages here that were written with another account,
/// before the diary of this one is turned on or opened.
class ApartPages extends StatefulWidget {
  const ApartPages({super.key, required this.count, required this.onChosen});

  final int count;

  /// Goes on, with whether they go along.
  final ValueChanged<bool> onChosen;

  @override
  State<ApartPages> createState() => _ApartPagesState();
}

class _ApartPagesState extends State<ApartPages> {
  bool _goAlong = false;

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '다른 계정에서 쓴 일지가 있어요',
    note: '이 기기에 있는 ${widget.count}장을 어떻게 할까요?',
    applyLabel: '다음',
    onApply: () => widget.onChosen(_goAlong),
    children: [
      const SizedBox(height: 6),
      AppSegmentedControl<bool>(
        segments: const [
          AppSegment(value: false, label: '이 기기에만 두기'),
          AppSegment(value: true, label: '함께 보관하기'),
        ],
        selected: _goAlong,
        onSelected: (goAlong) => setState(() => _goAlong = goAlong),
      ),
      Semantics(
        liveRegion: true,
        child: RecordNote(VaultWords.apart(goAlong: _goAlong), top: 12),
      ),
    ],
  );
}
