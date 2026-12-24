import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/services/location/nearby_location_service.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher_string.dart';

/// Asks, before the phone is asked, to use the person's location under the
/// location-based service terms: what it is for, how long it is kept, and
/// where the terms are, all before they agree.
class NearbyConsentSheet extends StatelessWidget {
  const NearbyConsentSheet({super.key, this.showsList = true});

  /// Whether agreeing goes on to the nearby list, as from the job list, or
  /// only records the agreement, as from settings.
  final bool showsList;

  /// Whether the person agreed.
  static Future<bool> show({bool showsList = true}) async =>
      await showDuitBottomSheet<bool>(
        context: Get.context!,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => NearbyConsentSheet(showsList: showsList),
      ) ??
      false;

  static Future<void> openTerms() async {
    try {
      if (await launchUrlString(
        NearbyLocationService.termsUrl,
        mode: LaunchMode.inAppBrowserView,
      )) {
        return;
      }
    } on PlatformException {
      // Falls through to the message below.
    }
    AppUtils.showSnackBar('약관을 열 수 없어요. 잠시 후 다시 시도해 주세요');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AppBottomSheetHandle(),
            const SizedBox(height: 4),
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: colors.accentSurface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.near_me_rounded,
                  size: 28,
                  color: colors.accent,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(
                '내 주변 공고를 보려면\n위치 정보가 필요해요',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.4,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '현재 위치에서 가까운 공고부터 보여드려요.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              decoration: BoxDecoration(
                color: colors.mutedSurface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Point(
                    icon: Icons.route_outlined,
                    title: '거리 계산에만 써요',
                    body: '공고 근무지까지 거리를 재고 가까운 순으로 정렬해요.',
                  ),
                  _Point(
                    icon: Icons.delete_outline_rounded,
                    title: '위치는 저장하지 않아요',
                    body: '검색에 쓴 뒤 바로 지우고, 기기에도 남기지 않아요.',
                  ),
                  _Point(
                    icon: Icons.history_rounded,
                    title: '이용 기록만 6개월 보관해요',
                    body: '로그인 중이면 법에 따라 이용 일시·목적만 남겨요.',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _TermsLink(onTap: openTerms),
            Text(
              '만 14세 이상만 동의할 수 있어요.\n동의는 앱 설정에서 언제든 철회할 수 있어요.',
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 20),
            AppNormalButton(
              text: showsList ? '동의하고 내 주변 보기' : '동의하기',
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: colors.muted,
              ),
              child: const Text(
                '다음에 할게요',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: MergeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(icon, size: 20, color: colors.icon),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    body,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TermsLink extends StatelessWidget {
  const _TermsLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      link: true,
      label: '필수, 위치기반서비스 이용약관 보기',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Text(
                '[필수]',
                style: TextStyle(
                  color: colors.accent,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '위치기반서비스 이용약관',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text('보기', style: TextStyle(color: colors.muted, fontSize: 13)),
              Icon(Icons.chevron_right_rounded, size: 18, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
