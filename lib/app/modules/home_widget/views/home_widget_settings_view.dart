import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/home_widget/widgets/pinned_duty_card.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/under_duties_keeper.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The home-screen widgets: what each shows, how to add it, and whether they
/// may show names.
class HomeWidgetSettingsView extends StatelessWidget {
  const HomeWidgetSettingsView({super.key});

  @override
  Widget build(BuildContext context) {
    final service = HomeWidgetService.ensureRegistered();
    final regions = Get.isRegistered<JobFilterService>()
        ? Get.find<JobFilterService>().filter.workRegions
        : null;
    return SettingsPageScaffold(
      title: '홈 화면 위젯',
      children: [
        if (service.hasDuties) ...[
          _DutyWidgetCard(service: service),
          const SizedBox(height: 20),
        ],
        if (service.canPinDuty) ...[
          PinnedDutyCard(service),
          const SizedBox(height: 20),
        ],
        if (service.hasDDay) ...[
          _WidgetCard(
            offer: const HomeWidgetOffer(HomeWidgetKind.dDay),
            description: [
              '캘린더에서 정한 디데이',
              if (defaultTargetPlatform == TargetPlatform.iOS) '잠금 화면 지원',
            ].join(' · '),
            service: service,
          ),
          const SizedBox(height: 20),
        ],
        if (service.hasFriends) ...[
          _WidgetCard(
            offer: const HomeWidgetOffer(HomeWidgetKind.together),
            description: [
              '친구와 다음에 같이 쉬는 날',
              if (defaultTargetPlatform == TargetPlatform.iOS) '잠금 화면 지원',
            ].join(' '),
            service: service,
          ),
          const SizedBox(height: 20),
        ],
        _WidgetCard(
          offer: const HomeWidgetOffer(HomeWidgetKind.schedule),
          description: '북마크한 행사와 공고의 남은 날',
          service: service,
        ),
        const SizedBox(height: 20),
        _WidgetCard(
          offer: HomeWidgetOffer(
            HomeWidgetKind.newJobs,
            regions: regions ?? const {},
            facilities: const {HomeWidgetService.defaultFacility},
          ),
          description: '마지막으로 본 뒤 올라온 공고 수',
          service: service,
        ),
        const SizedBox(height: 32),
        SettingsGroup(
          title: '표시',
          children: [
            Obx(
              () => SettingsToggleTile(
                icon: Icons.visibility_off_outlined,
                title: '이름 가리기',
                subtitle:
                    '병원과 행사${service.hasDuties ? ', 일정' : ''}'
                    '${service.hasDDay ? ', 디데이' : ''}'
                    '${service.hasFriends ? ', 친구' : ''} 이름 빼고 날짜만',
                checked: service.hidesNames.value,
                onToggle: () =>
                    service.setHidesNames(!service.hidesNames.value),
              ),
            ),
          ],
        ),
        _Redraw(service),
      ],
    );
  }
}

/// For somebody whose widgets stand still.
class _Redraw extends StatelessWidget {
  const _Redraw(this.service);

  final HomeWidgetService service;

  Future<void> _redraw() async {
    final isDone = await service.redraw();
    if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
    AppUtils.showSnackBar(
      isDone ? '위젯을 다시 그렸어요' : '위젯을 다시 그리지 못했어요. 다시 시도해 주세요.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    const note =
        '안드로이드 15부터는 앱을 강제 종료하면 듀잇을 다시 열 때까지 위젯이 멈춰요. '
        '갤럭시는 배터리 설정의 절전 예외에 듀잇을 넣어 두면 오래 안 열어도 멈추지 않아요.';
    return Obx(() {
      // There has to be one that can stand still.
      if (service.installed.value?.isEmpty ?? true) return const SizedBox();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          SettingsCard(
            child: SettingsTile(
              icon: Icons.refresh_rounded,
              title: '위젯 다시 그리기',
              subtitle: '${isAndroid ? '회색이거나 ' : ''}예전 모습 그대로일 때 눌러 주세요',
              onTap: _redraw,
            ),
          ),
          if (isAndroid)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
              child: Text(
                AppUtils.keepWords(note),
                semanticsLabel: note,
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 13,
                  height: 1.5,
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// The roster, which shows something else at each size.
class _DutyWidgetCard extends StatefulWidget {
  const _DutyWidgetCard({required this.service});

  final HomeWidgetService service;

  @override
  State<_DutyWidgetCard> createState() => _DutyWidgetCardState();
}

class _DutyWidgetCardState extends State<_DutyWidgetCard>
    with AutomaticKeepAliveClientMixin {
  HomeWidgetSize _size = HomeWidgetSize.small;

  /// The size somebody chose stays while the card is out of sight.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return _WidgetCard(
      offer: HomeWidgetOffer(HomeWidgetKind.duty, size: _size),
      choice: AppSegmentedControl(
        segments: [
          const AppSegment(value: HomeWidgetSize.small, label: '다음 근무'),
          const AppSegment(value: HomeWidgetSize.medium, label: '2주'),
          const AppSegment(value: HomeWidgetSize.large, label: '한 달'),
          if (defaultTargetPlatform == TargetPlatform.iOS)
            const AppSegment(value: HomeWidgetSize.lock, label: '잠금 화면'),
        ],
        selected: _size,
        onSelected: (size) => setState(() => _size = size),
      ),
      below: _size == HomeWidgetSize.small || _size == HomeWidgetSize.lock
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _UnderDutiesRow(widget.service.underDuties),
                _PaperSwitch(widget.service),
              ],
            ),
      description: '병가처럼 이유가 드러나는 휴가는 ‘휴’로 표시',
      service: widget.service,
    );
  }
}

/// Whether they lie on the paper of the calendar, where it has one.
class _PaperSwitch extends StatelessWidget {
  const _PaperSwitch(this.service);

  final HomeWidgetService service;

  @override
  Widget build(BuildContext context) => Obx(
    () => service.papered == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SettingsToggleTile(
              icon: Icons.wallpaper_rounded,
              title: '꾸민 달력 그대로',
              checked: service.showsPaper.value,
              onToggle: () => service.setShowsPaper(!service.showsPaper.value),
            ),
          ),
  );
}

/// What stands under the duties where there are weeks of them.
class _UnderDutiesRow extends StatelessWidget {
  const _UnderDutiesRow(this.keeper);

  final UnderDutiesKeeper keeper;

  @override
  Widget build(BuildContext context) => Obx(() {
    final friends = FriendService.current;
    final withDays = friends != null && friends.isOffered.value
        ? friends.withDays
        : const <Friend>[];
    final picked = keeper.choice.value;
    // Nothing shows of somebody who is no friend any more.
    final isGone =
        picked is UnderFriend &&
        !withDays.any((friend) => friend.id == picked.id);
    final choices = <(String, UnderDuties)>[
      ('일정', const UnderEntries()),
      ('근무만', const UnderNothing()),
      for (final friend in withDays) (friend.name, UnderFriend(friend.id)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ExcludeSemantics(
            child: Text(
              '근무 아래에',
              style: TextStyle(
                color: context.colors.secondaryText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ChoiceRow(
          label: '근무 아래에',
          margin: 16,
          children: [
            for (final (label, choice) in choices)
              ChoiceTag(
                label: label,
                isOn: isGone ? choice is UnderNothing : choice == picked,
                onTap: () => keeper.choose(choice),
              ),
          ],
        ),
      ],
    );
  });
}

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.offer,
    required this.description,
    required this.service,
    this.choice,
    this.below,
  });

  final HomeWidgetOffer offer;
  final String description;
  final HomeWidgetService service;

  /// Between what it can look like.
  final Widget? choice;

  /// Under the preview, from one side of the card to the other.
  final Widget? below;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SettingsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Above the preview, which changes its height with it.
                if (choice case final choice?) ...[
                  choice,
                  const SizedBox(height: 12),
                ],
                AppAnimatedSize(child: HomeWidgetPreviewStage(offer: offer)),
              ],
            ),
          ),
          AppAnimatedSize(
            child: below == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: below,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  offer.kind.displayName,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppUtils.keepWords(description),
                  semanticsLabel: description,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 14),
                Obx(
                  () => AppNormalButton(
                    text: offer.isForLockScreen
                        ? '잠금 화면에 놓는 법'
                        : service.isInstalled(offer.kind)
                        ? '하나 더 추가하기'
                        : '홈 화면에 추가하기',
                    onTap: () => HomeWidgetOfferSheet.add(offer),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
