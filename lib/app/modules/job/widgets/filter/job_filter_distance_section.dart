import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_subtitle.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// How far from the phone postings may be, picked like the page's other
/// conditions. Picked while nearby is off, it says the place is found on
/// apply, before the person is asked for it.
class JobFilterDistanceSection extends GetView<JobFilterViewController> {
  const JobFilterDistanceSection({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            SearchFilterSectionTitle('거리'),
            SizedBox(width: 8),
            Flexible(child: SearchFilterSectionSubtitle('현재 위치 기준')),
          ],
        ),
        Obx(
          () => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final km in <int?>[null, ...controller.nearbyRadii])
                IntrinsicWidth(
                  child: Semantics(
                    label: km == null ? '거리 제한 없음' : '$km킬로미터 이내',
                    excludeSemantics: true,
                    button: true,
                    selected: controller.isRadiusSelected(km),
                    child: CategoryTag(
                      name: km == null ? '전체' : '${km}km',
                      isSelected: controller.isRadiusSelected(km),
                      onTap: () => controller.selectRadius(km),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Obx(
          () => controller.findsPlaceOnApply
              ? const _Note('적용하면 현재 위치를 확인하고 가까운 순으로 보여드려요.')
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(Icons.near_me_outlined, size: 14, color: colors.accent),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
