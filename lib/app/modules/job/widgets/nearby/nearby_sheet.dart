import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Nearby postings, turned on: how far they reach, the place they are
/// measured from, and the way back to the whole list.
class NearbySheet extends StatelessWidget {
  const NearbySheet({super.key, required this.controller});

  final JobViewController controller;

  static Future<void> show(JobViewController controller) =>
      showDuitBottomSheet<void>(
        context: Get.context!,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => NearbySheet(controller: controller),
      );

  void _close(BuildContext context) => Navigator.of(context).pop();

  /// Closes once the thumb has slid to the pick, unless the sheet has gone
  /// by then.
  void _closeSoon(BuildContext context) {
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    final wait = DuoMotion.durationOf(context) == Duration.zero
        ? Duration.zero
        : const Duration(milliseconds: 260);
    Future<void>.delayed(wait, () {
      if (route?.isCurrent ?? false) navigator.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Obx(() {
          final origin = controller.nearbyOrigin;
          final radius = controller.nearbyRadiusKm;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AppBottomSheetHandle(),
              Semantics(
                header: true,
                child: Text(
                  '내 주변 공고',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '현재 위치에서 가까운 공고를 모아 보여드려요.',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              _PlaceCard(
                foundAt: origin?.foundAt,
                approximate: origin?.approximate ?? false,
                locating: controller.isLocating,
                onRelocate: () {
                  _close(context);
                  controller.turnOnNearby();
                },
              ),
              const SizedBox(height: 24),
              Text(
                '거리',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              AppSegmentedControl<int?>(
                segments: [
                  const AppSegment(
                    value: null,
                    label: '전체',
                    semanticLabel: '거리 제한 없음',
                  ),
                  for (final km in JobViewController.nearbyRadii)
                    AppSegment(
                      value: km,
                      label: '${km}km',
                      semanticLabel: '$km킬로미터 이내',
                    ),
                ],
                selected: radius,
                onSelected: (km) {
                  HapticFeedback.selectionClick();
                  controller.setNearbyRadius(km);
                  _closeSoon(context);
                },
              ),
              const SizedBox(height: 14),
              _Note(
                icon: Icons.info_outline_rounded,
                text: '근무지 주소가 확인된 공고만 보여요.',
              ),
              const SizedBox(height: 24),
              OutlinedButton(
                onPressed: () {
                  _close(context);
                  controller.turnOffNearby();
                },
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: colors.text,
                  side: BorderSide(color: colors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  '내 주변 끄기',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          );
        }),
      ),
    );
  }
}

/// The place distances are measured from, said without the place itself.
class _PlaceCard extends StatelessWidget {
  const _PlaceCard({
    required this.foundAt,
    required this.approximate,
    required this.locating,
    required this.onRelocate,
  });

  final DateTime? foundAt;
  final bool approximate;
  final bool locating;
  final VoidCallback onRelocate;

  String get _when {
    final at = foundAt;
    if (at == null) return '';
    final minutes = DateTime.now().difference(at).inMinutes;
    if (minutes < 1) return '방금 확인했어요';
    if (minutes < 60) return '$minutes분 전에 확인했어요';
    return '${minutes ~/ 60}시간 전에 확인했어요';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.accentSurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.my_location_rounded,
                  size: 18,
                  color: colors.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        approximate ? '현재 위치 (대략)' : '현재 위치',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        locating ? '위치를 찾고 있어요' : _when,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: locating ? null : onRelocate,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('다시 찾기'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: colors.accent,
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (approximate) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 6, 0),
              child: Divider(height: 1, color: colors.border),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _Note(
                icon: Icons.blur_on_rounded,
                text: '기기가 대략적인 위치만 알려 줘서 거리가 몇 km 어긋날 수 있어요.',
                action: '정확한 위치 켜기',
                onAction: () =>
                    Get.find<NearbyLocationService>().openAppSettings(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: 15, color: colors.muted),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 12.5,
                  height: 1.5,
                ),
              ),
              if (action case final action?)
                TextButton(
                  onPressed: onAction,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 40),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    foregroundColor: colors.accent,
                    textStyle: const TextStyle(
                      fontFamily: FontFamily.pretendard,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(action),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
