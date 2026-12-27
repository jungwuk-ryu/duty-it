import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/search_filter/widgets/date_range_filter_fields.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/modules/search_filter/widgets/sections/search_filter_section.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class SearchFilterRecruitmentSection extends SearchFilterSection {
  const SearchFilterRecruitmentSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final mode = controller.recruitment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SearchFilterSectionTitle('모집 기간'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in RecruitmentFilter.values)
              IntrinsicWidth(
                child: CategoryTag(
                  name: option.label,
                  isSelected: mode == option,
                  onTap: () => controller.recruitment = option,
                ),
              ),
          ],
        ),
        if (mode == RecruitmentFilter.withoutClosed) ...[
          const SizedBox(height: 10),
          Text(
            '모집이 끝난 행사는 빼고 보여드려요. '
            '마감일을 알 수 없는 행사는 시작하기 전까지 나와요.',
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
        if (mode == RecruitmentFilter.dateRange) ...[
          const SizedBox(height: 12),
          DateRangeFilterFields(
            label: '모집 기간',
            from: controller.recruitmentDateFrom,
            to: controller.recruitmentDateTo,
            onFromChanged: (date) => controller.recruitmentDateFrom = date,
            onToChanged: (date) => controller.recruitmentDateTo = date,
          ),
          const SizedBox(height: 10),
          Text(
            '이 기간에 모집하는 행사를 찾아요. 한쪽 날짜만 선택해도 돼요.',
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ],
    );
  });
}

class SearchFilterEventDatesSection extends SearchFilterSection {
  const SearchFilterEventDatesSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(
    () => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SearchFilterSectionTitle('행사 기간'),
        DateRangeFilterFields(
          label: '행사 기간',
          from: controller.eventDateFrom,
          to: controller.eventDateTo,
          onFromChanged: (date) => controller.eventDateFrom = date,
          onToChanged: (date) => controller.eventDateTo = date,
        ),
      ],
    ),
  );
}
