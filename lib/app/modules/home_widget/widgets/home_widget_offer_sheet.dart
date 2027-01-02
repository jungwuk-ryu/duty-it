import 'dart:io';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_timing.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/ios_version.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/beside_d_day.dart';
import 'package:duty_it/app/modules/home_widget/widgets/d_day_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_lock_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/duty_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/home_scene.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/lock_scene.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/widget_guide.dart';
import 'package:duty_it/app/modules/home_widget/widgets/home_widget_preview.dart';
import 'package:duty_it/app/modules/home_widget/widgets/together_widget_preview.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/home_widget/widget_d_day.dart';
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
  late bool _showsGuide = widget.showsGuide || _offer.isForLockScreen;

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
      HomeWidgetKind.duty => ('이 근무표, 홈 화면에서도 볼까요?', '다음 근무와 쉬는 날을 홈 화면에서'),
      HomeWidgetKind.dDay => ('이 디데이, 홈 화면에서도 볼까요?', '그날까지 남은 날 표시'),
      HomeWidgetKind.together => (
        '같이 쉬는 날, 홈 화면에서도 볼까요?',
        '친구와 같이 쉬는 날을 홈 화면에서',
      ),
      HomeWidgetKind.schedule => ('이 마감, 홈 화면에서도 볼까요?', '마감까지 남은 날 표시'),
      HomeWidgetKind.newJobs => (
        '새 공고, 홈 화면에서도 볼까요?',
        '${WidgetText.conditions(_offer.regions, _offer.facilities)}의 새 공고 수',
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
          '나중에',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    ];
  }

  List<Widget> _guide() => [
    const SizedBox(height: 8),
    _title(
      _offer.isForLockScreen
          ? '잠금 화면에 놓기'
          : '‘${_offer.kind.displayName}’ 위젯 추가하기',
    ),
    const SizedBox(height: 18),
    WidgetGuide(
      steps: HomeWidgetGuide.steps(
        _offer.kind,
        size: _offer.size,
        hasAssistant: AssistantService.current?.available.value ?? false,
      ),
      wallpaper: _offer.isForLockScreen
          ? const [Color(0xFF232B52), Color(0xFF4A3F78)]
          : null,
      builder: (context, at) => Theme(
        data: PreviewStage.themeOf(context),
        child: _offer.isForLockScreen
            ? LockScene(
                at: at,
                name: _offer.kind.displayName,
                next: _half(isWeek: false),
                week: _half(isWeek: true),
              )
            : HomeScene(
                at: at,
                size: _offer.size ?? _usualSize,
                isAndroid: HomeWidgetGuide.isAndroid,
                hasEditMenu: HomeWidgetGuide.hasEditMenu(),
                hasEditBrush: HomeWidgetGuide.hasEditBrush(),
                name: HomeWidgetGuide.nameOf(_offer.kind, _offer.size),
                child: _picture,
              ),
      ),
    ),
    const SizedBox(height: 8),
    AppNormalButton(text: '확인', onTap: () => Navigator.of(context).pop()),
    const SizedBox(height: 8),
  ];

  /// The widget as it is now. It does not move, whatever goes on around it.
  late final Widget _picture = RepaintBoundary(
    child: OfferedWidget(offer: _offer),
  );

  /// The shape of one that comes in no others.
  HomeWidgetSize get _usualSize => _offer.kind == HomeWidgetKind.newJobs
      ? HomeWidgetSize.medium
      : HomeWidgetSize.small;

  Widget _half({required bool isWeek}) => DutyLockPreview.half(
    roster: DutyStore.current?.roster.value ?? DutyRoster.empty,
    timing: DutyStore.current?.timing.value ?? const DutyTiming(),
    now: HomeWidgetService.current?.readNow(),
    isWeek: isWeek,
  );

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

  @override
  Widget build(BuildContext context) =>
      PreviewStage(child: OfferedWidget(offer: offer));
}

/// The widget as it will look, with what the person has.
class OfferedWidget extends StatelessWidget {
  const OfferedWidget({super.key, required this.offer});

  final HomeWidgetOffer offer;

  /// What stands beside it in the calendar.
  static BesideDDay? _besideDDay(DDay? dDay) {
    if (dDay == null || !Get.isRegistered<DecorController>()) return null;
    if (dDay.picture case final picture?) return PhotoBeside(picture.image);
    final decor = Get.find<DecorController>();
    return switch (decor.dDayItem) {
      final item? => ItemBeside(item, decor.poseOn(dDay.date)),
      null => null,
    };
  }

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
  Widget build(BuildContext context) => Obx(() {
    final service = HomeWidgetService.current;
    final hidesNames = service?.hidesNames.value ?? false;
    final duties = DutyStore.current;
    final now = service?.readNow();
    return switch (offer.kind) {
      HomeWidgetKind.duty when offer.isForLockScreen => DutyLockPreview(
        roster: duties?.roster.value ?? DutyRoster.empty,
        timing: duties?.timing.value ?? const DutyTiming(),
        now: now,
      ),
      HomeWidgetKind.duty => DutyWidgetPreview(
        roster: duties?.roster.value ?? DutyRoster.empty,
        timing: duties?.timing.value ?? const DutyTiming(),
        size: offer.size ?? HomeWidgetSize.small,
        under: service?.underDuties.shown.value ?? const NothingUnderDuties(),
        decor: service?.paperShown,
        hidesNames: hidesNames,
        now: now,
      ),
      HomeWidgetKind.dDay => DDayWidgetPreview(
        dDay: service?.dDay ?? WidgetDDay.none,
        beside: _besideDDay(service?.dDay?.dDay),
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
  });
}

/// How to add a widget by hand, as this system words it.
abstract final class HomeWidgetGuide {
  static List<String> steps(
    HomeWidgetKind kind, {
    HomeWidgetSize? size,
    bool hasAssistant = false,
    TargetPlatform? platform,
    String? systemVersion,
  }) {
    final version = systemVersion ?? Platform.operatingSystemVersion;
    if (size == HomeWidgetSize.lock) {
      return [
        '잠금 화면을 길게 누르고 ‘사용자화’',
        '시계 아래 칸을 누르고 ‘듀잇’',
        '옆으로 넘겨 ‘${kind.displayName}’나 ‘이번 주’ 고르기',
        // Before iOS 18 nothing else could go there.
        if (hasAssistant && iosVersionOf(version) >= 18)
          '손전등이나 카메라 자리에는 ‘AI 콩이’',
      ];
    }
    if ((platform ?? defaultTargetPlatform) == TargetPlatform.iOS) {
      return [
        '홈 화면 빈 곳을 길게 누르기',
        if (!hasEditMenu(version))
          '왼쪽 위 + 누르기'
        else if (hasEditBrush(version))
          '왼쪽 위 붓 단추에서 ‘위젯 추가’'
        else
          '왼쪽 위 ‘편집’에서 ‘위젯 추가’',
        if (size == null)
          '‘듀잇’에서 ‘${kind.displayName}’ 추가하기'
        else
          '‘듀잇’의 ‘${kind.displayName}’에서 ${_iosNames[size]} 크기 고르기',
      ];
    }
    return [
      '홈 화면 빈 곳을 길게 누르기',
      '‘위젯’ 누르기',
      '‘듀잇’에서 ‘${size == null ? kind.displayName : androidNames[size]}’ 끌어다 놓기',
    ];
  }

  static bool get isAndroid => defaultTargetPlatform != TargetPlatform.iOS;

  /// Whether the way there is in a menu: iOS 18 moved it from a plus button.
  static bool hasEditMenu([String? systemVersion]) =>
      iosVersionOf(systemVersion ?? Platform.operatingSystemVersion) >= 18;

  /// Whether a brush stands there in place of the word: iOS 27 draws one.
  static bool hasEditBrush([String? systemVersion]) =>
      iosVersionOf(systemVersion ?? Platform.operatingSystemVersion) >= 27;

  /// What a widget goes by where it is chosen from.
  static String nameOf(HomeWidgetKind kind, HomeWidgetSize? size) =>
      isAndroid && size != null ? androidNames[size]! : kind.displayName;

  static const _iosNames = {
    HomeWidgetSize.small: '작은',
    HomeWidgetSize.medium: '중간',
    HomeWidgetSize.large: '큰',
  };

  /// There each size of the roster is a widget of its own, by these names.
  static const androidNames = {
    HomeWidgetSize.small: '다음 근무',
    HomeWidgetSize.medium: '2주 근무표',
    HomeWidgetSize.large: '한 달 근무표',
  };
}
