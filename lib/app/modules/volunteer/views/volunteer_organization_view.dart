import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_organization_controller.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:duty_it/app/widgets/listing_tile.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/app/widgets/toggle_action_button.dart';
import 'package:duty_it/app/widgets/volunteer_program_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// An organization's page: its name and area, the alert for its new
/// programs, then the programs it takes applications for and those it took
/// before.
class VolunteerOrganizationView extends StatefulWidget {
  const VolunteerOrganizationView({super.key});

  @override
  State<VolunteerOrganizationView> createState() =>
      _VolunteerOrganizationViewState();
}

class _VolunteerOrganizationViewState extends State<VolunteerOrganizationView>
    with SignInRefresh {
  // A program can lead to its organization over another organization's page.
  late final String _tag = 'volunteer-organization-${identityHashCode(this)}';
  VolunteerOrganizationController? _controller;

  @override
  void initState() {
    super.initState();
    final controller = VolunteerOrganizationController.fromArguments(
      Get.arguments,
    );
    if (controller == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppUtils.showSnackBar('기관 정보를 불러오지 못했어요.');
        AppUtils.back();
      });
      return;
    }
    _controller = Get.put(controller, tag: _tag);
  }

  @override
  void dispose() {
    if (_controller != null) {
      Get.delete<VolunteerOrganizationController>(tag: _tag);
    }
    super.dispose();
  }

  // The programs came from a guest's view; load the account's bookmarks.
  @override
  void onSignedIn() => _controller?.load();

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return Scaffold(backgroundColor: context.colors.canvas);
    }
    final layout = DuoLayoutData.of(context);
    final sideWidth = layout.sideBarWidth(MediaQuery.of(context));
    return DuitDetailScaffold(
      title: Obx(
        () => Text(
          controller.organization.value.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      onBack: AppUtils.back,
      extendBodyBehindAppBar: true,
      body: DisplayFeatureSubScreen(
        child: SafeArea(
          top: false,
          bottom: false,
          minimum: EdgeInsets.only(
            left: layout.verticalBarEdge == 'left' ? sideWidth : 0,
            right: layout.verticalBarEdge == 'right' ? sideWidth : 0,
          ),
          child: AdaptiveContent(
            maxWidth: 720,
            avoidFold: false,
            child: Builder(
              // Below the Scaffold, the top padding includes the bar.
              builder: (context) =>
                  _body(controller, MediaQuery.paddingOf(context)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(VolunteerOrganizationController controller, EdgeInsets inset) =>
      Obx(() {
        final organization = controller.organization.value;
        final loaded = controller.hasLoaded.value;
        final open = controller.openPrograms;
        final past = controller.pastPrograms;
        return RefreshIndicator.adaptive(
          edgeOffset: inset.top,
          onRefresh: controller.load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _Header(organization: organization, top: inset.top),
              ),
              // Shown once the page knows whether the alert is on.
              if (loaded) SliverToBoxAdapter(child: _Alert(controller)),
              if (!loaded)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: controller.loadFailed.value
                        ? EmptyStateMessage(
                            icon: Icons.wifi_off_rounded,
                            title: '기관 정보를 불러오지 못했어요',
                            message: '연결 상태를 확인하고 다시 시도해 주세요.',
                            actionLabel: '다시 시도',
                            onAction: controller.load,
                          )
                        : const CircularProgressIndicator.adaptive(),
                  ),
                )
              else ...[
                _sectionTitle('모집 중인 봉사', open.length),
                if (open.isEmpty)
                  const SliverToBoxAdapter(
                    child: EmptyStateMessage(
                      icon: Icons.volunteer_activism_outlined,
                      title: '지금 모집 중인 봉사가 없어요',
                      message: '새 봉사가 올라오면 이곳에 보여 드릴게요.',
                      padding: EdgeInsets.fromLTRB(24, 20, 24, 12),
                    ),
                  )
                else
                  _programs(controller, open),
                if (past.isNotEmpty) ...[
                  _sectionTitle('지난 모집', past.length),
                  _programs(controller, past),
                ],
              ],
              SliverToBoxAdapter(child: SizedBox(height: inset.bottom + 32)),
            ],
          ),
        );
      });

  Widget _sectionTitle(String title, int count) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
      child: Semantics(
        header: true,
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: title),
              TextSpan(
                text: ' $count',
                style: TextStyle(color: context.colors.accent),
              ),
            ],
          ),
          style: TextStyle(
            color: context.colors.text,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );

  Widget _programs(
    VolunteerOrganizationController controller,
    List<Rx<VolunteerProgram>> programs,
  ) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 20 - ListingTile.inset),
    sliver: SliverList.builder(
      itemCount: programs.length,
      itemBuilder: (_, index) {
        final programRx = programs[index];
        return Obx(
          () => VolunteerProgramTile(
            key: ValueKey(programRx.value.id),
            program: programRx.value,
            showsOrganization: false,
            onTap: () => controller.openProgram(programRx),
            onBookmarkTap: () {
              HapticFeedback.lightImpact();
              controller.toggleBookmark(programRx);
            },
          ),
        );
      },
    ),
  );
}

/// The alert for the organization's new programs, and what it does.
class _Alert extends StatelessWidget {
  const _Alert(this.controller);

  final VolunteerOrganizationController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Obx(() {
        final on = controller.hasAlert;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ToggleActionButton(
              on: on,
              busy: controller.isAlertBusy.value,
              icon: Icons.notifications_none_rounded,
              onIcon: Icons.notifications_active_rounded,
              label: '새 봉사 알림',
              onLabel: '알림 받는 중',
              strong: true,
              onTap: () => unawaited(controller.toggleAlert()),
            ),
            const SizedBox(height: 10),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                AppUtils.keepWords(
                  on
                      ? '새 봉사가 올라오면 알려드려요. 밤 9시부터 아침 8시 사이에 올라온 봉사는 아침에 모아서 보내요.'
                      : '알림을 켜면 이 기관에 새 봉사가 올라올 때 바로 알려드려요.',
                ),
                key: ValueKey(on),
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.organization, required this.top});

  final VolunteerOrganization organization;
  final double top;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final area = VolunteerText.area(organization.region, organization.sigungu);
    final counts = organization.programCount > 0
        ? '모집 중 ${organization.openProgramCount}개 · 전체 ${organization.programCount}개'
        : null;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top + 16, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: colors.accentSurface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.volunteer_activism_rounded,
              size: 28,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '봉사 기관',
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Semantics(
                  header: true,
                  child: Text(
                    organization.name.isEmpty ? '기관 정보 없음' : organization.name,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.4,
                      height: 1.3,
                    ),
                  ),
                ),
                if (area != null || counts != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    [?area, ?counts].join(' · '),
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
