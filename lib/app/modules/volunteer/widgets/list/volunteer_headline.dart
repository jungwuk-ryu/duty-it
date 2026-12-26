import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_feed_controller.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_sheets.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/widgets/condition_headline.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The volunteer list's title, which says and changes whom, where and what it
/// is for.
class VolunteerHeadline extends StatelessWidget {
  const VolunteerHeadline({super.key, required this.controller});

  final VolunteerFeedController controller;

  Future<void> _changeWho(BuildContext context) async {
    final picked = await VolunteerWhoSheet.show(
      context,
      controller.filter.eligibility,
    );
    if (picked == null) return;
    controller.applyFilter(controller.filter.copyWith(eligibility: picked));
  }

  Future<void> _changeWhere(BuildContext context) async {
    final picked = await VolunteerWhereSheet.show(
      context,
      controller.filter.regions,
    );
    if (picked == null) return;
    controller.applyFilter(controller.filter.copyWith(regions: picked));
  }

  Future<void> _changeWhat(BuildContext context) async {
    final picked = await VolunteerWhatSheet.show(context, controller.filter);
    if (picked == null) return;
    controller.applyFilter(
      controller.filter.copyWith(categories: picked.categories),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final filter = controller.filter;
    return ConditionHeadline(
      // The tab it is under is the page's title.
      fontSize: 22,
      opening: [
        HeadlinePart.condition(
          VolunteerConditionWords.who(filter.eligibility),
          hint: '대상 바꾸기',
          isSet: filter.eligibility != VolunteerEligibility.all,
          onTap: () => _changeWho(context),
        ),
        HeadlinePart.words(VolunteerConditionWords.forWhom(filter.eligibility)),
      ],
      rest: [
        HeadlinePart.condition(
          VolunteerConditionWords.where(filter),
          hint: '지역 바꾸기',
          isSet: filter.regions.isNotEmpty,
          onTap: () => _changeWhere(context),
        ),
        HeadlinePart.condition(
          VolunteerConditionWords.what(filter.categories),
          hint: '분야 바꾸기',
          isSet: filter.categories.isNotEmpty,
          onTap: () => _changeWhat(context),
        ),
        const HeadlinePart.words('봉사'),
      ],
    );
  });
}
