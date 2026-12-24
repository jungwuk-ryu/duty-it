import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_sheets.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/modules/job/widgets/nearby/nearby_sheet.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The page's title and the list's main conditions in one sentence: "예비
/// 간호사를 위한 전국 병원·시설 공고". A tap on whom, where or what changes it.
class JobHeadline extends StatelessWidget {
  const JobHeadline({super.key, required this.controller, this.trailing});

  final JobViewController controller;

  /// A way onward that sits at the end of the first line, or above it where
  /// the two do not fit.
  final Widget? trailing;

  static const double _fontSize = 25;
  static const double _lineHeight = 1.35;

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
    final who = JobConditionWords.who(filter.careerFilters);
    final where = JobConditionWords.where(filter);
    final what = JobConditionWords.what(filter.facilityTypes);
    final radius = controller.nearbyRadiusKm;
    final nearby = !controller.showsNearby
        ? null
        : radius == null
        ? '내 주변'
        : '내 주변 ${radius}km';
    final showsRegion = nearby == null || filter.workRegions.isNotEmpty;

    final sentence = [
      '$who를 위한',
      ?nearby,
      if (showsRegion) where,
      what,
      '공고',
    ].join(' ');
    final opening = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Slot(
          label: who,
          hint: '대상 바꾸기',
          isSet: filter.careerFilters.isNotEmpty,
          onTap: () => _changeWho(context),
        ),
        const _Words('를 위한'),
      ],
    );

    return Semantics(
      container: true,
      header: true,
      label: sentence,
      explicitChildNodes: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (trailing case final trailing?)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                // Where they do not fit, the way onward goes above.
                verticalDirection: VerticalDirection.up,
                spacing: 8,
                runSpacing: 6,
                children: [opening, trailing],
              )
            else
              opening,
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                if (nearby != null)
                  _Slot(
                    label: nearby,
                    hint: '거리 바꾸기',
                    isSet: true,
                    icon: Icons.near_me_rounded,
                    onTap: () => NearbySheet.show(controller),
                  ),
                if (showsRegion)
                  _Slot(
                    label: where,
                    hint: '지역 바꾸기',
                    isSet: filter.workRegions.isNotEmpty,
                    onTap: () => _changeWhere(context),
                  ),
                _Slot(
                  label: what,
                  hint: '기관 유형 바꾸기',
                  isSet: filter.facilityTypes.isNotEmpty,
                  onTap: () => _changeWhat(context),
                ),
                const _Words('공고'),
              ],
            ),
          ],
        ),
      ),
    );
  });

  static TextStyle _style(Color color) => TextStyle(
    color: color,
    fontSize: _fontSize,
    fontWeight: FontWeight.w800,
    letterSpacing: -.7,
    height: _lineHeight,
  );
}

/// The words between, which the sentence is read out with as a whole.
class _Words extends StatelessWidget {
  const _Words(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Text(text, style: JobHeadline._style(context.colors.text)),
  );
}

/// A part of the sentence to tap. One that narrows the list is in color.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.label,
    required this.hint,
    required this.isSet,
    required this.onTap,
    this.icon,
  });

  final String label;
  final String hint;
  final bool isSet;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = isSet ? colors.accent : colors.text;
    return Semantics(
      button: true,
      label: '$hint, 지금은 $label',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: color),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: isSet
                            ? colors.accent.withValues(alpha: .4)
                            : colors.disabled.withValues(alpha: .6),
                        width: 2,
                      ),
                    ),
                  ),
                  child: Text(
                    AppUtils.keepWords(label),
                    style: JobHeadline._style(color),
                  ),
                ),
              ),
              Icon(Icons.expand_more_rounded, size: 19, color: colors.accent),
            ],
          ),
        ),
      ),
    );
  }
}
