import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/company/widgets/find_companies_button.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_headline.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/widgets/search_row_button.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The job list's conditions: the headline that says and changes them, then
/// the search and the rest of the filter.
class JobHeader extends StatelessWidget {
  final JobViewController controller;

  const JobHeader({super.key, required this.controller});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        JobHeadline(
          controller: controller,
          trailing: const FindCompaniesButton(),
        ),
        _OpenedNotice(controller: controller),
        const SizedBox(height: 14),
        _SearchRow(controller: controller),
      ],
    ),
  );
}

class _SearchRow extends StatelessWidget {
  const _SearchRow({required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 8,
    children: [
      Expanded(
        child: HomeSearchBar(
          controller: controller.searchTextEditingController,
          hintText: '병원, 부서 검색',
        ),
      ),
      Obx(() {
        // A list a widget opened has no place to measure from.
        if (controller.openedConditions != null) return const SizedBox.shrink();
        final isOn = controller.isNearby;
        final isLocating = controller.isLocating;
        return SearchRowButton(
          label: isLocating ? '위치 찾는 중' : '내 주변',
          isOn: isOn,
          onTap: isLocating
              ? null
              : isOn
              ? () => NearbySheet.show(controller)
              : controller.turnOnNearby,
          child: isLocating
              ? SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.colors.accent,
                  ),
                )
              : Icon(
                  isOn ? Icons.near_me_rounded : Icons.near_me_outlined,
                  size: 20,
                ),
        );
      }),
      Obx(
        () => SearchRowButton.filter(
          isOn: JobConditionWords.conditions(
            controller.filter,
            isUnderHeadline: true,
          ).isNotEmpty,
          onTap: controller.openJobFilterPage,
        ),
      ),
    ],
  );
}

/// Why the list is not under the person's own conditions, and the way back
/// to those.
class _OpenedNotice extends StatelessWidget {
  const _OpenedNotice({required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    if (controller.openedConditions == null) return const SizedBox.shrink();
    final colors = context.colors;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      children: [
        Text(
          '위젯에 맞춘 목록이에요',
          style: TextStyle(color: colors.muted, fontSize: 13.5, height: 1.5),
        ),
        TextButton(
          onPressed: controller.returnToOwnFilter,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(48, 44),
            foregroundColor: colors.accent,
          ),
          child: const Text(
            '내 조건으로 보기',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  });
}
