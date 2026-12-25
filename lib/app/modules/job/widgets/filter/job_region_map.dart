import 'dart:math' as math;

import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/modules/job/widgets/filter/joined_cells.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The regions to pick from, each where it is on the map, and the groups of
/// them people look in together.
class JobRegionMap extends StatelessWidget {
  const JobRegionMap({
    super.key,
    required this.picked,
    required this.onChanged,
  });

  /// Empty for the whole country.
  final Set<WorkRegion> picked;
  final ValueChanged<Set<WorkRegion>> onChanged;

  static const _places = <WorkRegion, (int column, int row)>{
    WorkRegion.incheon: (0, 0),
    WorkRegion.seoul: (1, 0),
    WorkRegion.gyeonggi: (2, 0),
    WorkRegion.gangwon: (3, 0),
    WorkRegion.chungnam: (0, 1),
    WorkRegion.sejong: (1, 1),
    WorkRegion.chungbuk: (2, 1),
    WorkRegion.gyeongbuk: (3, 1),
    WorkRegion.jeonbuk: (0, 2),
    WorkRegion.daejeon: (1, 2),
    WorkRegion.daegu: (2, 2),
    WorkRegion.ulsan: (3, 2),
    WorkRegion.jeonnam: (0, 3),
    WorkRegion.gwangju: (1, 3),
    WorkRegion.gyeongnam: (2, 3),
    WorkRegion.busan: (3, 3),
    WorkRegion.jeju: (0, 4),
  };

  /// From the north down, as on the map beside them.
  static const _groups = ['전국', '수도권', '충청권', '대구·경북', '부울경', '광주·전남'];

  void _toggle(Set<WorkRegion> regions) => onChanged(
    regions.isEmpty
        ? const {}
        : picked.containsAll(regions)
        ? picked.difference(regions)
        : picked.union(regions),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const between = 16.0;
      final scaler = MediaQuery.textScalerOf(context);
      final groupsWidth = scaler.scale(13) * 4.6 + 26;
      final beside = constraints.maxWidth - groupsWidth - between;
      // Beside the map, or above it where they would leave it too narrow.
      final isBeside =
          beside >= JoinedCells.widthFor(context, columns: 4, ems: 2.4);
      final map = SizedBox(
        width: math.min(isBeside ? beside : constraints.maxWidth, 360),
        child: JoinedCells<WorkRegion>(
          // 제주 is across the sea.
          apartRows: const {4},
          cells: [
            for (final MapEntry(key: region, value: (column, row))
                in _places.entries)
              JoinedCell(
                value: region,
                label: region.displayName,
                column: column,
                row: row,
              ),
          ],
          picked: picked,
          onTap: (region) => _toggle({region}),
        ),
      );
      final groups = [
        for (final name in _groups)
          if (WidgetRegions.groups[name] case final regions?)
            IntrinsicWidth(
              child: CategoryTag(
                name: name,
                compact: true,
                isSelected: regions.isEmpty
                    ? picked.isEmpty
                    : picked.containsAll(regions),
                onTap: () {
                  HapticFeedback.selectionClick();
                  _toggle(regions);
                },
              ),
            ),
      ];
      return isBeside
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: between,
              children: [
                map,
                SizedBox(
                  width: groupsWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final group in groups)
                        FittedBox(fit: BoxFit.scaleDown, child: group),
                    ],
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Wrap(spacing: 8, children: groups),
                map,
              ],
            );
    },
  );
}
