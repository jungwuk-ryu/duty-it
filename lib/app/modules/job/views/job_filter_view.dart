import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_answer.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_career_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_distance_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_employment_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_facility_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_region_section.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_shift_section.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What postings to look for: every condition as cells to fill in, and below
/// them, always in sight, the sentence they make and how many postings it
/// leaves.
class JobFilterView extends StatefulWidget {
  const JobFilterView({super.key});

  @override
  State<JobFilterView> createState() => _JobFilterViewState();
}

class _JobFilterViewState extends State<JobFilterView> {
  /// The app bar takes over the title once the page's own is under it.
  final _titleShown = ValueNotifier(false);

  JobFilterViewController get controller => Get.find<JobFilterViewController>();

  @override
  void dispose() {
    _titleShown.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth == 0) {
      _titleShown.value =
          notification.metrics.pixels >
          MediaQuery.textScalerOf(context).scale(40);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    Widget inPane(Widget child) => SafeArea(
      top: false,
      bottom: false,
      minimum: EdgeInsets.only(
        left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
        right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
      ),
      child: AdaptiveContent(maxWidth: 720, avoidFold: false, child: child),
    );

    return DuitDetailScaffold(
      title: ValueListenableBuilder(
        valueListenable: _titleShown,
        builder: (context, shown, title) => AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: title,
        ),
        child: const Text('채용 필터'),
      ),
      actions: _ResetButton(controller: controller),
      onBack: AppUtils.back,
      body: DisplayFeatureSubScreen(
        child: LayoutBuilder(
          builder: (context, constraints) {
            // On a short screen or with large text the sentence would take
            // the room of what it is about, so it goes on after that.
            final keepsSentence =
                constraints.maxHeight >=
                MediaQuery.textScalerOf(context).scale(480);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: _onScroll,
                    child: inPane(
                      _Conditions(
                        controller: controller,
                        endsWithSentence: !keepsSentence,
                      ),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: context.colors.surface,
                    border: Border(
                      top: BorderSide(color: context.colors.border),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: inPane(
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 12,
                          children: [
                            if (keepsSentence) const JobFilterSentence(),
                            const JobFilterApplyButton(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Conditions extends StatelessWidget {
  const _Conditions({required this.controller, required this.endsWithSentence});

  final JobFilterViewController controller;
  final bool endsWithSentence;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
    children: [
      Semantics(
        header: true,
        child: Text(
          AppUtils.keepWords('어떤 공고를 찾고 있나요?'),
          semanticsLabel: '어떤 공고를 찾고 있나요?',
          style: TextStyle(
            color: context.colors.text,
            fontSize: 25,
            fontWeight: FontWeight.w800,
            letterSpacing: -.7,
            height: 1.35,
          ),
        ),
      ),
      // In the order the sentence has them.
      for (final section in [
        const JobFilterCareerSection(),
        const JobFilterShiftSection(),
        const JobFilterRegionSection(),
        if (controller.offersDistance) const JobFilterDistanceSection(),
        const JobFilterFacilitySection(),
        const JobFilterEmploymentSection(),
        if (endsWithSentence) const JobFilterSentence(),
      ])
        Padding(padding: const EdgeInsets.only(top: 32), child: section),
    ],
  );
}

class _ResetButton extends StatelessWidget {
  const _ResetButton({required this.controller});

  final JobFilterViewController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Along Duo's side there is only the width of an icon.
    final isAtSide = DuoLayoutData.of(context).verticalBarEdge != null;
    return Obx(
      () => TextButton(
        onPressed: controller.isAnySet
            ? () {
                HapticFeedback.selectionClick();
                controller.reset();
              }
            : null,
        style: TextButton.styleFrom(
          foregroundColor: colors.text,
          disabledForegroundColor: colors.disabled,
          minimumSize: const Size.square(DuitAppBarActions.buttonExtent),
          padding: EdgeInsets.symmetric(horizontal: isAtSide ? 3 : 14),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        // No larger than the title beside it may get.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.34,
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '초기화',
              maxLines: 1,
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }
}
