import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_subtitle.dart';
import 'package:duty_it/app/modules/search_filter/widgets/search_filter_section_title.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_filter_view_controller.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/filter_page_scaffold.dart';
import 'package:duty_it/app/widgets/simple_app_bar.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class VolunteerFilterView extends GetView<VolunteerFilterViewController> {
  const VolunteerFilterView({super.key});

  @override
  Widget build(BuildContext context) {
    return FilterPageScaffold(
      header: SimpleAppBar(
        title: '봉사 검색 필터',
        endChildren: [
          TextButton(
            onPressed: controller.reset,
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 48),
              foregroundColor: context.colors.secondaryText,
            ),
            child: const Text('초기화', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(width: 14),
        ],
      ),
      sections: [
        _Section(
          title: '참여 대상',
          subtitle: '참여할 수 있는 봉사만 보여요',
          children: (draft) => [
            for (final eligibility in VolunteerEligibility.values)
              _Choice(
                eligibility == VolunteerEligibility.all
                    ? '전체'
                    : eligibility.displayName,
                selected: draft.eligibility == eligibility,
                onTap: () => controller.selectEligibility(eligibility),
              ),
          ],
        ),
        _Section(
          title: '분야',
          subtitle: '중복 선택 가능',
          children: (draft) => [
            for (final category in VolunteerCategory.values)
              _Choice(
                category.displayName,
                selected: controller.isCategoryShown(category),
                onTap: () => controller.toggleCategory(category),
              ),
          ],
        ),
        _Section(
          title: '지역',
          subtitle: '중복 선택 가능',
          children: (draft) => [
            _Choice(
              '전국',
              selected: draft.regions.isEmpty,
              onTap: controller.clearRegions,
            ),
            for (final region in controller.regions)
              _Choice(
                region.displayName,
                selected: draft.regions.contains(region),
                onTap: () => controller.toggleRegion(region),
              ),
          ],
        ),
        _Section(
          title: '활동 요일',
          subtitle: '고른 요일에 활동하는 봉사',
          children: (draft) => [
            _Choice(
              '전체',
              selected: draft.weekdays.isEmpty,
              onTap: controller.clearWeekdays,
            ),
            for (final day in Weekday.values)
              _Choice(
                day.shortName,
                selected: draft.weekdays.contains(day),
                onTap: () => controller.toggleWeekday(day),
              ),
          ],
        ),
        _Section(
          title: '시간대',
          subtitle: '중복 선택 가능',
          children: (draft) => [
            _Choice(
              '전체',
              selected: draft.timeSlots.isEmpty,
              onTap: controller.clearTimeSlots,
            ),
            for (final slot in VolunteerTimeSlot.values)
              _Choice(
                slot.displayName,
                selected: draft.timeSlots.contains(slot),
                onTap: () => controller.toggleTimeSlot(slot),
              ),
          ],
        ),
        _Section(
          title: '활동 방식',
          children: (draft) => [
            for (final (label, online) in const [
              ('전체', null),
              ('대면', false),
              ('비대면', true),
            ])
              _Choice(
                label,
                selected: draft.online == online,
                onTap: () => controller.selectOnline(online),
              ),
          ],
        ),
        _Section(
          title: '모집 예정인 봉사',
          children: (draft) => [
            _Choice(
              '보기',
              selected: draft.includeUpcoming,
              onTap: () => controller.includeUpcoming = true,
            ),
            _Choice(
              '안보기',
              selected: !draft.includeUpcoming,
              onTap: () => controller.includeUpcoming = false,
            ),
          ],
        ),
      ],
      onApply: controller.apply,
    );
  }
}

class _Section extends GetView<VolunteerFilterViewController> {
  const _Section({required this.title, this.subtitle, required this.children});

  final String title;
  final String? subtitle;
  final List<Widget> Function(VolunteerFilter draft) children;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SearchFilterSectionTitle(title),
            if (subtitle != null) ...[
              const SizedBox(width: 8),
              Flexible(child: SearchFilterSectionSubtitle(subtitle)),
            ],
          ],
        ),
        Obx(
          () => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: children(controller.draft),
          ),
        ),
      ],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.label, {required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IntrinsicWidth(
    child: CategoryTag(name: label, isSelected: selected, onTap: onTap),
  );
}
