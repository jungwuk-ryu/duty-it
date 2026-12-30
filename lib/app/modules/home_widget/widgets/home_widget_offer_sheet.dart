import 'dart:io';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/together_widget_preview.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/home_widget/widget_together.dart';
import 'package:duty_it/app/services/home_widget/widget_under_duties.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

/// Offers to put a widget on the home screen, showing it with what the
/// person has. Where the system cannot add it for them, the sheet goes on to
/// show how.
class HomeWidgetOfferSheet extends StatefulWidget {
  const HomeWidgetOfferSheet(this.offer, {super.key, this.showsGuide = false});

  final HomeWidgetOffer offer;

  /// Starts with how to add it, for someone who already chose to.
  final bool showsGuide;

  static Future<void> show(HomeWidgetOffer offer, {bool showsGuide = false}) =>
      showDuitBottomSheet<void>(
        context: Get.context!,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => HomeWidgetOfferSheet(offer, showsGuide: showsGuide),
      );

  /// Adds the widget through the system, or opens the sheet on how to.
  static Future<void> add(HomeWidgetOffer offer) async {
    if (await HomeWidgetService.current?.add(offer) == true) return;
    await show(offer, showsGuide: true);
  }

  @override
  State<HomeWidgetOfferSheet> createState() => _HomeWidgetOfferSheetState();
}

class _HomeWidgetOfferSheetState extends State<HomeWidgetOfferSheet> {
  late bool _showsGuide = widget.showsGuide;

  HomeWidgetOffer get _offer => widget.offer;

  Future<void> _add() async {
    final navigator = Navigator.of(context);
    final added = await HomeWidgetService.current?.add(_offer) ?? false;
    if (!mounted) return;
    if (added) {
      navigator.pop();
    } else {
      setState(() => _showsGuide = true);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppBottomSheetHandle(),
          if (_showsGuide) ..._guide() else ..._introduction(),
        ],
      ),
    ),
  );

  List<Widget> _introduction() {
    final (title, message) = switch (_offer.kind) {
      HomeWidgetKind.duty => (
        '이 근무표, 홈 화면에서도 볼까요?',
        '앱을 열지 않아도 다음 근무와 쉬는 날이 보여요.',
      ),
      HomeWidgetKind.together => (
        '같이 쉬는 날, 홈 화면에서도 볼까요?',
        '앱을 열지 않아도 친구와 다음에 언제 같이 쉬는지 보여요.',
      ),
      HomeWidgetKind.schedule => (
        '이 마감, 홈 화면에서도 볼까요?',
        '앱을 열지 않아도 며칠 남았는지 보여요.',
      ),
      HomeWidgetKind.newJobs => (
        '새 공고, 홈 화면에서도 볼까요?',
        '${WidgetText.conditions(_offer.regions, _offer.facilities)}의 새 공고가 몇 건인지 세어 드려요.',
      ),
    };
    return [
      HomeWidgetPreviewStage(offer: _offer),
      const SizedBox(height: 24),
      _title(title),
      const SizedBox(height: 8),
      _message(message),
      const SizedBox(height: 24),
      AppNormalButton(text: '홈 화면에 추가하기', onTap: _add),
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        style: TextButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          foregroundColor: context.colors.muted,
        ),
        child: const Text(
          '나중에 할게요',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    ];
  }

  List<Widget> _guide() => [
    const SizedBox(height: 8),
    _title('‘${_offer.kind.displayName}’ 위젯 추가하기'),
    const SizedBox(height: 24),
    for (final (index, step) in HomeWidgetGuide.steps(
      _offer.kind,
      size: _offer.size,
    ).indexed) ...[
      _GuideStep(number: index + 1, text: step),
      const SizedBox(height: 16),
    ],
    const SizedBox(height: 8),
    AppNormalButton(text: '확인', onTap: () => Navigator.of(context).pop()),
    const SizedBox(height: 8),
  ];

  Widget _title(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: context.colors.text,
      fontSize: 19,
      fontWeight: FontWeight.w700,
      letterSpacing: -.3,
      height: 1.4,
    ),
  );

  Widget _message(String text) => Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      color: context.colors.muted,
      fontSize: 14,
      fontWeight: FontWeight.w400,
      height: 1.5,
    ),
  );
}

/// The widget on a patch of home screen.
class HomeWidgetPreviewStage extends StatelessWidget {
  const HomeWidgetPreviewStage({super.key, required this.offer});

  final HomeWidgetOffer offer;

  /// Postings the job list has loaded that the widget would list too: open
  /// ones, from the offered kinds of employers.
  List<JobPosting> _loadedJobs() => [
    if (Get.isRegistered<JobViewController>())
      for (final Rx(value: job)
          in Get.find<JobViewController>().pagingState.items ??
              const <Rx<JobPosting>>[])
        if (!job.isClosed &&
            (offer.facilities.isEmpty ||
                offer.facilities.contains(job.facilityType)))
          job,
  ];

  @override
  Widget build(BuildContext context) => Theme(
    // The home screen and its widgets follow the phone's look, even when the
    // app keeps a theme of its own.
    data: MediaQuery.platformBrightnessOf(context) == Brightness.dark
        ? AppTheme.dark
        : AppTheme.light,
    child: Builder(
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 12),
        decoration: BoxDecoration(
          color: context.colors.mutedSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Obx(() {
              final service = HomeWidgetService.current;
              final hidesNames = service?.hidesNames.value ?? false;
              final duties = DutyStore.current;
              final now = service?.readNow();
              return switch (offer.kind) {
                HomeWidgetKind.duty => DutyWidgetPreview(
                  roster: duties?.roster.value ?? DutyRoster.empty,
                  timing: duties?.timing.value ?? const DutyTiming(),
                  size: offer.size ?? HomeWidgetSize.small,
                  under:
                      service?.underDuties.shown.value ??
                      const NothingUnderDuties(),
                  hidesNames: hidesNames,
                  now: now,
                ),
                HomeWidgetKind.together => TogetherWidgetPreview(
                  together: service?.together ?? WidgetTogether.nobody,
                  hidesNames: hidesNames,
                  now: now,
                ),
                HomeWidgetKind.schedule => ScheduleWidgetPreview(
                  schedule: service?.schedule.value,
                  hidesNames: hidesNames,
                ),
                HomeWidgetKind.newJobs => NewJobsWidgetPreview(
                  regions: offer.regions,
                  facilities: offer.facilities,
                  jobs: _loadedJobs(),
                  hidesNames: hidesNames,
                ),
              };
            }),
          ),
        ),
      ),
    ),
  );
}

class _GuideStep extends StatelessWidget {
  const _GuideStep({required this.number, required this.text});

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.accentSurface,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: colors.accent,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                text,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How to add a widget by hand, as this system words it.
abstract final class HomeWidgetGuide {
  static List<String> steps(
    HomeWidgetKind kind, {
    HomeWidgetSize? size,
    TargetPlatform? platform,
    String? systemVersion,
  }) {
    if ((platform ?? defaultTargetPlatform) == TargetPlatform.iOS) {
      return [
        '홈 화면의 빈 곳을 길게 눌러요.',
        // iOS 18 moved it from a plus button into a menu.
        _iosVersion(systemVersion ?? Platform.operatingSystemVersion) >= 18
            ? '왼쪽 위 ‘편집’에서 ‘위젯 추가’를 눌러요.'
            : '왼쪽 위 + 버튼을 눌러요.',
        if (size == null)
          '‘듀잇’을 찾아 ‘${kind.displayName}’ 위젯을 추가해요.'
        else
          '‘듀잇’을 찾아 ‘${kind.displayName}’에서 ${_iosNames[size]} 크기를 골라요.',
      ];
    }
    return [
      '홈 화면의 빈 곳을 길게 눌러요.',
      '‘위젯’을 눌러요.',
      '‘듀잇’에서 ‘${size == null ? kind.displayName : androidNames[size]}’ 위젯을 끌어다 놓아요.',
    ];
  }

  static const _iosNames = {
    HomeWidgetSize.small: '작은',
    HomeWidgetSize.medium: '중간',
    HomeWidgetSize.large: '큰',
  };

  /// There each size of the roster is a widget of its own, by these names.
  @visibleForTesting
  static const androidNames = {
    HomeWidgetSize.small: '다음 근무',
    HomeWidgetSize.medium: '2주 근무표',
    HomeWidgetSize.large: '한 달 근무표',
  };

  /// "Version 18.2 (Build 22C152)".
  static int _iosVersion(String text) =>
      int.tryParse(RegExp(r'\d+').firstMatch(text)?.group(0) ?? '') ?? 18;
}
