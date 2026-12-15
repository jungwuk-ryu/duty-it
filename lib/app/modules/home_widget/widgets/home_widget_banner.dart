import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Tells someone who already has bookmarks, once, that the home screen can
/// count down to them.
class HomeWidgetBanner extends StatelessWidget {
  const HomeWidgetBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = HomeWidgetService.current;
    if (service == null) return const SizedBox.shrink();
    return Obx(() {
      if (!service.showsBanner.value) return const SizedBox.shrink();
      final colors = context.colors;
      return Padding(
        padding: const EdgeInsets.only(top: 14),
        child: TapScale(
          child: Material(
            color: colors.accentSurface,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: service.openBannerOffer,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                child: Row(
                  children: [
                    IconTile(
                      Icons.widgets_outlined,
                      background: colors.surface,
                      color: colors.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '북마크한 일정을 홈 화면에서 보세요',
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            '앱을 열지 않아도 며칠 남았는지 보여요.',
                            style: TextStyle(
                              color: colors.muted,
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: service.dismissBanner,
                      tooltip: '닫기',
                      iconSize: 18,
                      color: colors.muted,
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
