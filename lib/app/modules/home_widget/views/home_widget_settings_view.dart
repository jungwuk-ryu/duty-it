import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_offer_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_page_scaffold.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/job_filter/job_filter_service.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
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
                subtitle: '병원과 행사 이름을 빼고 날짜만 보여요',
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

class _WidgetCard extends StatelessWidget {
  const _WidgetCard({
    required this.offer,
    required this.description,
    required this.service,
  });

  final HomeWidgetOffer offer;
  final String description;
  final HomeWidgetService service;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SettingsCard(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HomeWidgetPreviewStage(offer: offer),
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
              description,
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
