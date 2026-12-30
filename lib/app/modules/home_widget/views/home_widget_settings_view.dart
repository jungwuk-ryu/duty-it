import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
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
        if (service.hasFriends) ...[
          _WidgetCard(
            offer: const HomeWidgetOffer(HomeWidgetKind.together),
            description: [
              '친구와 다음에 언제 같이 쉬는지 보여요.',
              if (defaultTargetPlatform == TargetPlatform.iOS)
                '잠금 화면에도 놓을 수 있어요.',
            ].join(' '),
            service: service,
          ),
          const SizedBox(height: 20),
        ],
        _WidgetCard(
          offer: const HomeWidgetOffer(HomeWidgetKind.schedule),
          description: '북마크한 행사와 공고가 며칠 남았는지 보여요.',
          service: service,
        ),
        const SizedBox(height: 20),
        _WidgetCard(
          offer: HomeWidgetOffer(
            HomeWidgetKind.newJobs,
            regions: regions ?? const {},
            facilities: const {HomeWidgetService.defaultFacility},
          ),
          description: '채용 목록을 마지막으로 본 뒤 올라온 공고를 세어요.',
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
                subtitle: service.hasFriends
                    ? '병원과 행사, 친구 이름을 빼고 날짜만 보여요'
                    : '병원과 행사 이름을 빼고 날짜만 보여요',
                checked: service.hidesNames.value,
                onToggle: () =>
                    service.setHidesNames(!service.hidesNames.value),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The roster, which shows something else at each size.
class _DutyWidgetCard extends StatefulWidget {
  const _DutyWidgetCard({required this.service});

  final HomeWidgetService service;

  @override
  State<_DutyWidgetCard> createState() => _DutyWidgetCardState();
}

class _DutyWidgetCardState extends State<_DutyWidgetCard> {
  HomeWidgetSize _size = HomeWidgetSize.small;

  @override
  Widget build(BuildContext context) => _WidgetCard(
    offer: HomeWidgetOffer(HomeWidgetKind.duty, size: _size),
    choice: AppSegmentedControl(
      segments: const [
        AppSegment(value: HomeWidgetSize.small, label: '다음 근무'),
        AppSegment(value: HomeWidgetSize.medium, label: '2주'),
        AppSegment(value: HomeWidgetSize.large, label: '한 달'),
      ],
      selected: _size,
      onSelected: (size) => setState(() => _size = size),
    ),
    description: [
      if (defaultTargetPlatform == TargetPlatform.iOS) '잠금 화면에도 놓을 수 있어요.',
      '병가처럼 이유가 드러나는 휴가는 ‘휴’로만 보여요.',
    ].join(' '),
    service: widget.service,
  );
}

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.offer,
    required this.description,
    required this.service,
    this.choice,
  });

  final HomeWidgetOffer offer;
  final String description;
  final HomeWidgetService service;

  /// Between what it can look like.
  final Widget? choice;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SettingsCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Above the preview, which changes its height with it.
            if (choice case final choice?) ...[
              choice,
              const SizedBox(height: 12),
            ],
            AppAnimatedSize(child: HomeWidgetPreviewStage(offer: offer)),
            const SizedBox(height: 16),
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
              style: TextStyle(color: colors.muted, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 14),
            Obx(
              () => AppNormalButton(
                text: service.isInstalled(offer.kind)
                    ? '하나 더 추가하기'
                    : '홈 화면에 추가하기',
                onTap: () => HomeWidgetOfferSheet.add(offer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
