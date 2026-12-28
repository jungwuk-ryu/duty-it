import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/material.dart';

/// From when on the ward sees my duties.
class WardVisibilityField extends StatelessWidget {
  const WardVisibilityField({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  final WardVisibility selected;
  final ValueChanged<WardVisibility> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const RowsHeading('내 근무를 언제부터 보여 줄까요?'),
      const SizedBox(height: 6),
      AppSegmentedControl<WardVisibility>(
        segments: [
          for (final visibility in WardVisibility.values)
            AppSegment(value: visibility, label: visibility.label),
        ],
        selected: selected,
        onSelected: onSelected,
      ),
      Semantics(
        liveRegion: true,
        child: RecordNote(switch (selected) {
          WardVisibility.joinedMonth => '그보다 앞선 달의 근무는 병동에 안 보여요.',
          WardVisibility.today => '지난 근무는 날마다 가려져요.',
          WardVisibility.all => '달력에 적어 둔 지난 근무까지 보여요.',
        }, top: 8),
      ),
    ],
  );
}
