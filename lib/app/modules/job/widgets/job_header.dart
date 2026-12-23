import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/company/widgets/find_companies_button.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_headline.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/gen/assets.gen.dart';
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
        return _HeaderButton(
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
      Obx(() {
        // The headline and the list's own switches show the others.
        final filter = controller.filter;
        final isOn = filter.employmentTypes.isNotEmpty || !filter.showClosed;
        return _HeaderButton(
          label: '필터',
          isOn: isOn,
          onTap: controller.openJobFilterPage,
          child: Builder(
            builder: (context) => AppAssetIcon(
              asset: Assets.icons.filter.path,
              width: 19,
              height: 19,
              color: IconTheme.of(context).color,
            ),
          ),
        );
      }),
    ],
  );
}

/// A square beside the search, as tall and rounded as it is.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.label,
    required this.isOn,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isOn;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      selected: isOn,
      child: IconButton(
        tooltip: label,
        onPressed: onTap,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(48),
          backgroundColor: isOn ? colors.accentSurface : colors.surface,
          foregroundColor: isOn ? colors.accent : colors.icon,
          side: BorderSide(color: isOn ? colors.accent : colors.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
          padding: EdgeInsets.zero,
        ),
        icon: child,
      ),
    );
  }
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
