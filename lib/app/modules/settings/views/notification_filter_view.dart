import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_filter_controller.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

class NotificationFilterView extends GetView<NotificationFilterController> {
  const NotificationFilterView({super.key});

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: Text(controller.mode.title),
      onBack: AppUtils.back,
      actions: Obx(
        () => IconButton(
          tooltip: '알림 조건 초기화',
          onPressed: controller.canApply ? controller.resetDrafts : null,
          icon: const Icon(Icons.restart_alt_rounded),
          style: IconButton.styleFrom(
            minimumSize: const Size.square(DuitAppBarActions.buttonExtent),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
      ),
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          top: false,
          minimum: EdgeInsets.only(
            left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
            right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
          ),
          child: AdaptiveContent(
            maxWidth: 720,
            avoidFold: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Obx(() {
                    if (controller.isLoading.value) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (controller.hasLoadError.value) {
                      return Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('알림 조건을 불러오지 못했어요.'),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: controller.load,
                              child: const Text('다시 시도'),
                            ),
                          ],
                        ),
                      );
                    }

                    return AbsorbPointer(
                      absorbing: controller.isSaving.value,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
                        children: [
                          Text(
                            controller.mode.description,
                            style: TextStyle(
                              color: context.colors.secondaryText,
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                          const SizedBox(height: 24),
                          // Who the person is comes first: it narrows every
                          // condition below.
                          if (controller.isVolunteerMode) ...[
                            const _SectionHeader(title: '참여 대상'),
                            const SizedBox(height: 4),
                            const _SectionNote('참여할 수 있는 봉사만 알려드려요.'),
                            const SizedBox(height: 10),
                            _EligibilityChips(controller: controller),
                            const SizedBox(height: 28),
                          ],
                          const _SectionHeader(title: '키워드'),
                          const SizedBox(height: 10),
                          _KeywordInput(controller: controller),
                          const SizedBox(height: 12),
                          _SelectedDraftsWrap(
                            drafts: controller.drafts.values
                                .where((draft) => draft.type.isKeyword)
                                .toList(),
                            onRemove: controller.removeDraft,
                          ),
                          if (controller.isEventMode) ...[
                            const SizedBox(height: 28),
                            const _SectionHeader(title: '행사 유형'),
                            const SizedBox(height: 10),
                            _EventTypeChips(controller: controller),
                            const SizedBox(height: 28),
                            const _SectionHeader(title: '주최'),
                            const SizedBox(height: 10),
                            _HostSelectionField(controller: controller),
                            const SizedBox(height: 12),
                            _SelectedDraftsWrap(
                              drafts: controller.drafts.values
                                  .where(
                                    (draft) =>
                                        draft.type ==
                                        NotificationSubscriptionType.eventHost,
                                  )
                                  .toList(),
                              emptyText: '선택한 주최가 없어요.',
                              onRemove: controller.removeDraft,
                            ),
                          ] else if (controller.isVolunteerMode) ...[
                            const SizedBox(height: 28),
                            const _SectionHeader(title: '지역'),
                            const SizedBox(height: 4),
                            const _SectionNote(
                              '간호 역량을 쓰거나 병원·보건 현장에서 하는 봉사가 올라오면 알려드려요.',
                            ),
                            const SizedBox(height: 10),
                            _RegionChips(controller: controller),
                            if (controller.districtDrafts.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              _SelectedDraftsWrap(
                                drafts: controller.districtDrafts,
                                onRemove: controller.removeDraft,
                              ),
                            ],
                            const SizedBox(height: 28),
                            const _SectionHeader(title: '기관'),
                            const SizedBox(height: 10),
                            _TargetSearchField(
                              controller: controller.targetSearchController,
                              hintText: '기관 이름으로 찾아 보세요.',
                              readOnly: controller.isSaving.value,
                            ),
                            const SizedBox(height: 14),
                            _OrganizationList(controller: controller),
                          ] else ...[
                            const SizedBox(height: 28),
                            const _SectionHeader(title: '병원·시설'),
                            const SizedBox(height: 10),
                            _TargetSearchField(
                              controller: controller.targetSearchController,
                              hintText: '이름으로 찾거나 북마크한 곳에서 골라 보세요.',
                              readOnly: controller.isSaving.value,
                            ),
                            const SizedBox(height: 14),
                            _CompanyList(controller: controller),
                          ],
                        ],
                      ),
                    );
                  }),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Obx(
                      () => AppNormalButton(
                        enabled: controller.canApply,
                        onTap: controller.apply,
                        text: controller.isSaving.value
                            ? '저장 중'
                            : controller.willClearSubscriptions
                            ? '맞춤 알림 해제'
                            : '이 조건으로 알림 받기',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: context.colors.text,
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.20,
      ),
    );
  }
}

/// A line under a section's title on what its choices do.
class _SectionNote extends StatelessWidget {
  final String text;

  const _SectionNote(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      AppUtils.keepWords(text),
      style: TextStyle(color: context.colors.muted, fontSize: 13, height: 1.5),
    );
  }
}

class _KeywordInput extends StatelessWidget {
  final NotificationFilterController controller;

  const _KeywordInput({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller.keywordController,
              readOnly: controller.isSaving.value,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => controller.addKeyword(),
              onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
              style: TextStyle(
                color: context.colors.text,
                fontSize: 15,
                fontWeight: FontWeight.w400,
              ),
              decoration: InputDecoration(
                hintText: controller.mode.keywordHint,
                hintStyle: TextStyle(
                  color: context.colors.muted,
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                ),
                isDense: true,
                isCollapsed: true,
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            tooltip: '키워드 추가',
            onPressed: controller.isSaving.value ? null : controller.addKeyword,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            icon: Icon(Icons.add, color: context.colors.text, size: 24),
          ),
        ],
      ),
    );
  }
}

class _TargetSearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool readOnly;

  const _TargetSearchField({
    required this.controller,
    required this.hintText,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: TextField(
        controller: controller,
        readOnly: readOnly,
        textInputAction: TextInputAction.search,
        onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
        style: TextStyle(
          color: context.colors.text,
          fontSize: 15,
          fontWeight: FontWeight.w400,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: TextStyle(color: context.colors.muted, fontSize: 15),
          isDense: true,
          isCollapsed: true,
          border: InputBorder.none,
        ),
      ),
    );
  }
}

class _HostSelectionField extends StatelessWidget {
  final NotificationFilterController controller;

  const _HostSelectionField({required this.controller});

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: controller.showHostSelectionBottomModal,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        backgroundColor: context.colors.mutedSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '찾으시는 주최기관을 검색해 보세요.',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 15,
                fontWeight: FontWeight.w400,
                height: 1.20,
              ),
            ),
          ),
          Icon(Icons.chevron_right, color: context.colors.muted, size: 24),
        ],
      ),
    );
  }
}

class _SelectedDraftsWrap extends StatelessWidget {
  final List<NotificationSubscriptionDraft> drafts;
  final String emptyText;
  final void Function(String key) onRemove;

  const _SelectedDraftsWrap({
    required this.drafts,
    this.emptyText = '추가된 키워드가 없어요.',
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    if (drafts.isEmpty) {
      return Text(
        emptyText,
        style: TextStyle(
          color: context.colors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          height: 1.60,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 0,
      children: drafts
          .map(
            (draft) => _FilterChip(
              label: draft.label,
              selected: true,
              onTap: () => onRemove(draft.key),
            ),
          )
          .toList(),
    );
  }
}

class _EventTypeChips extends StatelessWidget {
  final NotificationFilterController controller;

  const _EventTypeChips({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => Wrap(
        spacing: 8,
        runSpacing: 0,
        children: controller.eventTypes
            .map(
              (eventType) => _FilterChip(
                key: ValueKey(eventType.code),
                label: eventType.name,
                selected: controller.isEventTypeSelected(eventType),
                onTap: () => controller.toggleEventType(eventType),
              ),
            )
            .toList(),
      ),
    );
  }
}

/// Everyone, nursing students or nurses: one is always chosen.
class _EligibilityChips extends StatelessWidget {
  final NotificationFilterController controller;

  const _EligibilityChips({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => Wrap(
        spacing: 8,
        runSpacing: 0,
        children: [
          for (final eligibility in VolunteerEligibility.values)
            _FilterChip(
              label: eligibility == VolunteerEligibility.all
                  ? '전체'
                  : eligibility.displayName,
              selected: controller.eligibility.value == eligibility,
              onTap: () => controller.selectEligibility(eligibility),
            ),
        ],
      ),
    );
  }
}

class _RegionChips extends StatelessWidget {
  final NotificationFilterController controller;

  const _RegionChips({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => Wrap(
        spacing: 8,
        runSpacing: 0,
        children: [
          for (final region in controller.regions)
            _FilterChip(
              label: region.displayName,
              selected: controller.isRegionSelected(region),
              onTap: () => controller.toggleRegion(region),
            ),
        ],
      ),
    );
  }
}

/// The organizations chosen, then a few with many programs open, or once a
/// name is typed, those the server found.
class _OrganizationList extends StatelessWidget {
  final NotificationFilterController controller;

  const _OrganizationList({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final picked = controller.pickedOrganizations;
      final offered = controller.offeredOrganizations;
      final searching = controller.targetQuery.value.trim().isNotEmpty;
      final Widget? status;
      if (!searching || offered.isNotEmpty) {
        status = null;
      } else if (controller.isSearchingOrganizations.value) {
        status = const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator.adaptive(),
            ),
          ),
        );
      } else if (controller.hasOrganizationSearchError.value) {
        status = _SearchFailed(
          message: '기관을 찾지 못했어요.',
          onRetry: controller.retryOrganizationSearch,
        );
      } else {
        status = const _EmptyText('찾는 기관이 없어요. 기관 이름의 일부만 입력해 보세요.');
      }
      if (picked.isEmpty && offered.isEmpty && status == null) {
        return const _EmptyText('기관 이름을 입력하면 바로 찾아 고를 수 있어요.');
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final organization in picked)
            _OrganizationOption(
              controller: controller,
              organization: organization,
            ),
          if (!searching && offered.isNotEmpty) ...[
            if (picked.isNotEmpty) const SizedBox(height: 12),
            Text(
              '모집 중인 봉사가 많은 기관',
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                height: 1.6,
              ),
            ),
          ],
          for (final organization in offered)
            _OrganizationOption(
              controller: controller,
              organization: organization,
            ),
          ?status,
        ],
      );
    });
  }
}

class _OrganizationOption extends StatelessWidget {
  final NotificationFilterController controller;
  final VolunteerOrganization organization;

  const _OrganizationOption({
    required this.controller,
    required this.organization,
  });

  @override
  Widget build(BuildContext context) {
    final open = organization.openProgramCount;
    final about = [
      ?VolunteerText.area(organization.region, organization.sigungu),
      if (open > 0) '모집 중 $open개',
    ].join(' · ');
    return Obx(
      () => _CheckRow(
        title: organization.name.isEmpty ? '기관 정보 없음' : organization.name,
        subtitle: about.isEmpty ? null : about,
        selected: controller.isOrganizationSelected(organization),
        onTap: () => controller.toggleOrganization(organization),
      ),
    );
  }
}

class _CompanyList extends StatelessWidget {
  final NotificationFilterController controller;

  const _CompanyList({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final companies = controller.filteredCompanies;
      final searching = controller.targetQuery.value.trim().isNotEmpty;
      if (companies.isEmpty) {
        if (searching && controller.isSearchingCompanies.value) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator.adaptive(),
              ),
            ),
          );
        }
        if (searching && controller.hasCompanySearchError.value) {
          return _SearchFailed(
            message: '병원·시설을 찾지 못했어요.',
            onRetry: controller.retryCompanySearch,
          );
        }
        return _EmptyText(
          searching
              ? '찾는 병원·시설이 없어요. 이름의 일부만 입력해 보세요.'
              : '북마크한 병원·시설이 없어요.\n이름을 입력하면 바로 찾아 고를 수 있어요.',
        );
      }

      return Column(
        children: companies
            .map(
              (company) =>
                  _CompanyOption(controller: controller, company: company),
            )
            .toList(),
      );
    });
  }
}

class _CompanyOption extends StatelessWidget {
  final NotificationFilterController controller;
  final NotificationCompany company;

  const _CompanyOption({required this.controller, required this.company});

  @override
  Widget build(BuildContext context) {
    return Obx(
      () => _CheckRow(
        title: company.name,
        selected: controller.isCompanySelected(company),
        onTap: () => controller.toggleCompany(company),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  final String title;

  /// A line under the title, such as where an organization is.
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  const _CheckRow({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final titleText = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: selected ? context.colors.accent : context.colors.text,
        fontSize: 15,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
        height: 1.60,
      ),
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: subtitle == null
                  ? titleText
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        titleText,
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.colors.muted,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
            ),
            Icon(
              Icons.check,
              color: selected ? context.colors.accent : AppColors.transparent,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      selected: selected,
      onSelected: (_) => onTap(),
      backgroundColor: context.colors.mutedSurface,
      selectedColor: context.colors.accentSurface,
      checkmarkColor: context.colors.accent,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      label: Text(
        label,
        style: TextStyle(
          color: selected
              ? context.colors.accent
              : context.colors.secondaryText,
          fontSize: 14,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          height: 1.20,
        ),
      ),
    );
  }
}

class _SearchFailed extends StatelessWidget {
  /// What could not be found, such as `기관을 찾지 못했어요.`
  final String message;
  final VoidCallback onRetry;

  const _SearchFailed({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Column(
        children: [
          Text(
            '$message\n연결 상태를 확인하고 다시 시도해 주세요.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.60,
            ),
          ),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('다시 시도'),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.accent,
              textStyle: const TextStyle(
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyText extends StatelessWidget {
  final String text;

  const _EmptyText(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Center(
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 14,
            fontWeight: FontWeight.w500,
            height: 1.60,
          ),
        ),
      ),
    );
  }
}
