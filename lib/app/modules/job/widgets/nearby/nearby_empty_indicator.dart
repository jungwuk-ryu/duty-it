import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:flutter/material.dart';

/// Nothing near enough: offers the next distance out, or the whole list.
class NearbyEmptyIndicator extends StatelessWidget {
  const NearbyEmptyIndicator({super.key, required this.controller});

  final JobViewController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = controller.nearbyRadiusKm;
    final wider = controller.widerNearbyRadius;
    final narrowed =
        controller.hasFilterChanges || controller.searchQuery.value.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: colors.mutedSurface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.location_searching_rounded,
              size: 24,
              color: colors.icon,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            radius == null
                ? '위치를 확인한 공고가 없어요'
                : '${radius}km 안에 ${narrowed ? '조건에 맞는 ' : ''}공고가 없어요',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            radius == null
                ? '근무지 주소를 확인한 공고만 거리로 찾을 수 있어요.'
                : '거리를 넓히면 더 많은 공고를 볼 수 있어요.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (wider != null)
                FilledButton(
                  onPressed: () => controller.setNearbyRadius(wider),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 44),
                    backgroundColor: colors.accent,
                    foregroundColor: AppColors.white,
                    shape: const StadiumBorder(),
                  ),
                  child: Text('${wider}km로 넓히기'),
                ),
              if (radius != null)
                OutlinedButton(
                  onPressed: () => controller.setNearbyRadius(null),
                  style: _outlined(colors),
                  child: const Text('거리 제한 없이 보기'),
                )
              else
                OutlinedButton(
                  onPressed: controller.turnOffNearby,
                  style: _outlined(colors),
                  child: const Text('전체 공고 보기'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  ButtonStyle _outlined(AppPalette colors) => OutlinedButton.styleFrom(
    minimumSize: const Size(48, 44),
    foregroundColor: colors.text,
    side: BorderSide(color: colors.border),
    shape: const StadiumBorder(),
  );
}
