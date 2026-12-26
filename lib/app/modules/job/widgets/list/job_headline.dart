import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_sheets.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/condition_headline.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The job list's title, which says and changes whom, where and what it is
/// for.
class JobHeadline extends StatelessWidget {
  const JobHeadline({super.key, required this.controller, this.trailing});

  final JobViewController controller;
  final Widget? trailing;

  Future<void> _changeWho(BuildContext context) async {
    final picked = await JobWhoSheet.show(
      context,
      controller.filter.careerFilters,
    );
    if (picked != null) controller.answerCareer(picked);
  }

  Future<void> _changeWhere(BuildContext context) async {
    final place = await JobWhereSheet.show(
      context,
      controller.filter.workRegions,
      // A list a widget opened has no place to measure from.
      offersNearby: controller.openedConditions == null,
    );
    switch (place) {
      case JobNearbyPlace():
        await controller.turnOnNearby();
      case JobRegionsPlace(:final regions):
        _applyOwn(controller.filter.copyWith(workRegions: regions));
      case null:
    }
  }

  Future<void> _changeWhat(BuildContext context) async {
    final picked = await JobWhatSheet.show(
      context,
      controller.filter.facilityTypes,
    );
    if (picked == null) return;
    _applyOwn(controller.filter.copyWith(facilityTypes: picked));
  }

  /// A place or a kind of employer chosen for good is what the home-screen
  /// widget of new postings goes by, so this is when to offer it.
  void _applyOwn(JobFilter filter) {
    controller.applyFilter(filter);
    if (controller.openedConditions == null) {
      HomeWidgetService.current?.onJobFilterApplied(filter);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    final radius = controller.nearbyRadiusKm;
    final nearby = !controller.showsNearby
        ? null
        : radius == null
        ? '내 주변'
        : '내 주변 ${radius}km';

    return ConditionHeadline(
      opening: [
        HeadlinePart.condition(
          JobConditionWords.who(filter.careerFilters),
          hint: '대상 바꾸기',
          isSet: filter.careerFilters.isNotEmpty,
          onTap: () => _changeWho(context),
        ),
        const HeadlinePart.words('를 위한'),
      ],
      rest: [
        if (nearby != null)
          HeadlinePart.condition(
            nearby,
            hint: '거리 바꾸기',
            isSet: true,
            icon: Icons.near_me_rounded,
            onTap: () => NearbySheet.show(controller),
          ),
        if (nearby == null || filter.workRegions.isNotEmpty)
          HeadlinePart.condition(
            JobConditionWords.where(filter),
            hint: '지역 바꾸기',
            isSet: filter.workRegions.isNotEmpty,
            onTap: () => _changeWhere(context),
          ),
        HeadlinePart.condition(
          JobConditionWords.what(filter.facilityTypes),
          hint: '기관 유형 바꾸기',
          isSet: filter.facilityTypes.isNotEmpty,
          onTap: () => _changeWhat(context),
        ),
        const HeadlinePart.words('공고'),
      ],
      trailing: trailing,
    );
  });
}
