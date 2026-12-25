import 'package:duty_it/app/core/enums/job_employment_type.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// On what contract, told in plain words for someone signing a first one.
class JobFilterEmploymentSection extends GetView<JobFilterViewController> {
  const JobFilterEmploymentSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final types = controller.filter.employmentTypes;
    return JobFilterSection(
      title: '고용 형태',
      note: types.length > 1
          ? null
          : switch (types.firstOrNull) {
              JobEmploymentType.fullTime => '계약 기간을 정하지 않는 자리예요',
              JobEmploymentType.contract => '계약 기간이 정해진 자리예요',
              _ => null,
            },
      child: AppSegmentedControl<JobEmploymentType?>(
        segments: [
          const AppSegment(value: null, label: '상관없음'),
          for (final type in supportedJobFilterEmploymentTypes)
            AppSegment(value: type, label: type.displayName),
        ],
        // A filter saved by an earlier version may hold both, which is
        // neither of these.
        selected: types.length > 1
            ? JobEmploymentType.unknown
            : types.firstOrNull,
        onSelected: (type) {
          HapticFeedback.selectionClick();
          controller.selectEmploymentType(type);
        },
      ),
    );
  });
}
