import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// How far from the phone postings may be. Picked while nearby is off, it
/// says the place is found on apply, before the person is asked for it.
class JobFilterDistanceSection extends GetView<JobFilterViewController> {
  const JobFilterDistanceSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(
    () => JobFilterSection(
      title: '현재 위치에서',
      note: controller.findsPlaceOnApply
          ? '적용하면 현재 위치를 확인하고 가까운 순으로 보여드려요'
          : controller.isNearby
          ? '근무지 주소가 확인된 공고만 보여요'
          : null,
      child: AppSegmentedControl<int?>(
        segments: [
          const AppSegment(value: null, label: '전체', semanticLabel: '거리 제한 없음'),
          for (final km in controller.nearbyRadii)
            AppSegment(
              value: km,
              label: '${km}km',
              semanticLabel: '$km킬로미터 이내',
            ),
        ],
        selected: controller.radiusKm,
        onSelected: (km) {
          HapticFeedback.selectionClick();
          controller.selectRadius(km);
        },
      ),
    ),
  );
}
