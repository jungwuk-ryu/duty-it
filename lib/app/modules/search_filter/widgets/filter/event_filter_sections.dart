import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/search_filter/controllers/search_filter_view_controller.dart';
import 'package:duty_it/app/modules/search_filter/widgets/date_range_filter_fields.dart';
import 'package:duty_it/app/modules/search_filter/widgets/event_condition_words.dart';
import 'package:duty_it/app/modules/search_filter/widgets/host_selection_bottom_modal.dart';
import 'package:duty_it/app/services/search_filter/models/search_filter.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/choice_cards.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/filter_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What kinds of events to look at, each with what there is of it. The kinds
/// are the server's, and can change while the page is open.
class EventFilterWhatSection extends GetView<SearchFilterViewController> {
  const EventFilterWhatSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final picked = controller.pickedTypes;
    return FilterSection(
      title: '카테고리',
      note: picked.isEmpty
          ? '고르지 않으면 모두 볼게요'
          : '${EventConditionWords.what(picked)} 행사를 볼게요',
      child: ChoiceCards<String>(
        choices: [
          for (final type in controller.eventTypes)
            Choice(
              value: type.code,
              title: type.name,
              note: EventConditionWords.examplesOf(type),
            ),
        ],
        picked: picked,
        onTap: controller.toggleType,
      ),
    );
  });
}

/// Whether what has closed is left out, or when applications are to be open.
class EventFilterRecruitmentSection
    extends GetView<SearchFilterViewController> {
  const EventFilterRecruitmentSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = controller.draft;
    return FilterSection(
      title: '모집 기간',
      note: switch (draft.recruitment) {
        RecruitmentFilter.all => null,
        RecruitmentFilter.withoutClosed =>
          '모집이 끝난 행사는 빼고 보여드려요. '
              '마감일을 알 수 없는 행사는 시작하기 전까지 나와요',
        RecruitmentFilter.dateRange =>
          draft.settled.recruitment == RecruitmentFilter.dateRange
              ? '이 기간에 하루라도 모집하는 행사를 보여드려요'
              : '시작일과 종료일 중 하나만 골라도 돼요',
      },
      child: AnimatedSize(
        duration: DuoMotion.durationOf(context) == Duration.zero
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            AppSegmentedControl<RecruitmentFilter>(
              segments: [
                for (final option in RecruitmentFilter.values)
                  AppSegment(value: option, label: option.label),
              ],
              selected: draft.recruitment,
              onSelected: (option) {
                HapticFeedback.selectionClick();
                controller.selectRecruitment(option);
              },
            ),
            if (draft.recruitment == RecruitmentFilter.dateRange)
              DateRangeFilterFields(
                label: '모집 기간',
                from: draft.recruitmentDateFrom,
                to: draft.recruitmentDateTo,
                onFromChanged: (day) => controller.recruitmentDateFrom = day,
                onToChanged: (day) => controller.recruitmentDateTo = day,
              ),
          ],
        ),
      ),
    );
  });
}

/// Who holds it: any host, or the one picked from the list of them.
class EventFilterHostSection extends GetView<SearchFilterViewController> {
  const EventFilterHostSection({super.key});

  @override
  Widget build(BuildContext context) => FilterSection(
    title: '주최',
    child: Obx(
      () => _HostField(
        host: controller.draft.host,
        onPick: () => HostSelectionBottomModal.show(
          context,
          onHostSelected: controller.selectHost,
          isSelected: (host) => host.id == controller.draft.host?.id,
        ),
        onClear: () {
          HapticFeedback.selectionClick();
          controller.selectHost(null);
        },
      ),
    ),
  );
}

class _HostField extends StatelessWidget {
  const _HostField({
    required this.host,
    required this.onPick,
    required this.onClear,
  });

  final Host? host;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(14);
    final host = this.host;
    final label = host?.name ?? '주최 기관 고르기';
    return Material(
      color: host == null ? colors.mutedSurface : colors.accentSurface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(
          color: host == null ? colors.mutedSurface : colors.accent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: onPick,
                borderRadius: radius,
                splashFactory: NoSplash.splashFactory,
                highlightColor: colors.text.withValues(alpha: .05),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 56),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      spacing: 10,
                      children: [
                        Icon(
                          Icons.business_outlined,
                          size: 20,
                          color: host == null ? colors.icon : colors.accent,
                        ),
                        Expanded(
                          child: Text(
                            AppUtils.keepWords(label),
                            semanticsLabel: label,
                            style: TextStyle(
                              color: host == null ? colors.text : colors.accent,
                              fontSize: 15,
                              fontWeight: host == null
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              letterSpacing: -.3,
                              height: 1.4,
                            ),
                          ),
                        ),
                        if (host == null)
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 22,
                            color: colors.icon,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (host != null)
            IconButton(
              tooltip: '주최 지우기',
              onPressed: onClear,
              color: colors.accent,
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
        ],
      ),
    );
  }
}

/// Whether the list goes on with the events that ended.
class EventFilterEndedSection extends GetView<SearchFilterViewController> {
  const EventFilterEndedSection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final draft = controller.draft;
    return FilterSection(
      title: '종료된 행사',
      note: draft.withoutClosed
          ? '마감 제외를 고르면 종료된 행사도 함께 빠져요'
          : draft.showEnded
          ? '아직 끝나지 않은 행사 뒤에 이어서 보여드려요'
          : null,
      child: AppSegmentedControl<bool>(
        segments: const [
          AppSegment(value: true, label: '보기'),
          AppSegment(value: false, label: '안 보기'),
        ],
        selected: draft.includeFinished,
        onSelected: (showsEnded) {
          HapticFeedback.selectionClick();
          controller.showEnded = showsEnded;
        },
      ),
    );
  });
}
