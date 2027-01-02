import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/extensions/host_x.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/event_content_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_type_catalog_service.dart';
import 'package:duty_it/app/services/siri_bridge_service.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/event/widgets/event_actions_menu.dart';
import 'package:duty_it/app/modules/event/widgets/event_host_card.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_box.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/widgets/detail_page_layout.dart';
import 'package:duty_it/app/widgets/event_image_backdrop.dart';
import 'package:duty_it/app/widgets/event_poster_viewer.dart';
import 'package:duty_it/app/widgets/ai_summary_card.dart';
import 'package:duty_it/app/widgets/detail_action_bar.dart';
import 'package:duty_it/app/widgets/detail_page_parts.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/event_poster_image.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

class EventDetailView extends StatelessWidget {
  final Rx<Event> eventRx;
  final EventDetail? initialDetail;
  final Future<void> Function() onBookmarkTap;
  final Object? posterHeroTag;

  const EventDetailView({
    super.key,
    required this.eventRx,
    this.initialDetail,
    required this.onBookmarkTap,
    this.posterHeroTag,
  });

  static Future<void>? open(
    BuildContext context, {
    required Rx<Event> eventRx,
    required Future<void> Function() onBookmarkTap,
    required Object posterHeroTag,
  }) {
    final duration = DuoMotion.durationOf(context);
    return Get.to<void>(
      () => EventDetailView(
        eventRx: eventRx,
        onBookmarkTap: onBookmarkTap,
        posterHeroTag: posterHeroTag,
      ),
      routeName: '/events/${eventRx.value.id}',
      transition: duration == Duration.zero
          ? Transition.noTransition
          : Transition.fadeIn,
      duration: duration,
      curve: Curves.easeOutCubic,
      popGesture: Theme.of(context).platform == TargetPlatform.iOS,
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final thumbnail = eventRx.value.thumbnail.trim();
    return EventImageBackdrop(
      image: AppUtils.isHttpUrl(thumbnail)
          ? CachedNetworkImageProvider(thumbnail)
          : null,
      child: _EventDetailContent(
        eventRx: eventRx,
        initialDetail: initialDetail,
        onBookmarkTap: onBookmarkTap,
        posterHeroTag: posterHeroTag,
      ),
    );
  });
}

class _EventDetailContent extends StatefulWidget {
  const _EventDetailContent({
    required this.eventRx,
    required this.initialDetail,
    required this.onBookmarkTap,
    required this.posterHeroTag,
  });

  final Rx<Event> eventRx;
  final EventDetail? initialDetail;
  final Future<void> Function() onBookmarkTap;
  final Object? posterHeroTag;

  @override
  State<_EventDetailContent> createState() => _EventDetailViewState();
}

class _EventDetailViewState extends State<_EventDetailContent>
    with SignInRefresh {
  final EventContentService _contentService = EventContentService();
  // Preserve in-flight actions when folding moves the menu between toolbars.
  final _actionsKey = GlobalKey();
  final _fallbackPosterHeroTag = Object();
  Object get _posterHeroTag => widget.posterHeroTag ?? _fallbackPosterHeroTag;
  bool _loading = true;
  bool _loadFailed = false;
  // The event has been taken down since the list was loaded.
  bool _isGone = false;
  bool _bookmarkBusy = false;
  bool _bookmarkTouched = false;
  String? _status;
  int? _viewCount;
  EventContentResult? _contentResult;
  // Siri acts on this event while the page shows it ("bookmark this").
  SiriScreen? _siriScreen;

  @override
  void initState() {
    super.initState();
    _siriScreen = SiriBridgeService.current?.showEvent(widget.eventRx);
    final eventId = widget.eventRx.value.id;
    unawaited(_recordView(eventId));
    unawaited(
      FirebaseAnalytics.instance.logSelectContent(
        contentType: 'event',
        itemId: eventId.toString(),
      ),
    );
    final initialDetail = widget.initialDetail;
    if (initialDetail != null) {
      _status = initialDetail.status;
      _viewCount = initialDetail.viewCount;
      _loading = false;
    } else {
      unawaited(_loadDetail());
    }
    unawaited(_loadContent(eventId));
  }

  @override
  void dispose() {
    final siriScreen = _siriScreen;
    if (siriScreen != null) SiriBridgeService.current?.hideScreen(siriScreen);
    _contentService.close();
    super.dispose();
  }

  Future<void> _loadContent(int eventId) async {
    setState(() => _contentResult = null);
    final result = await _contentService.fetch(eventId);
    if (mounted) setState(() => _contentResult = result);
  }

  Future<void> _recordView(int eventId) async {
    try {
      await Get.find<ApiClient>().increaseViewCount(eventId);
    } catch (_) {
      // View telemetry must not block reading an event.
    }
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _loadFailed = false;
      _isGone = false;
    });
    RequestResult<EventDetail>? result;
    try {
      result = await Get.find<ApiClient>().getEventDetail(
        widget.eventRx.value.id,
      );
    } catch (_) {
      // Keep the event data already loaded in the list when detail refresh fails.
    }
    if (!mounted) return;
    if (result is RequestSuccess<EventDetail>) {
      final detail = result.data;
      if (!_bookmarkTouched) {
        widget.eventRx.needsBookmarkRefresh = result.guestFallback;
      }
      widget.eventRx.value = _bookmarkTouched || result.guestFallback
          ? detail.event.copyWith(
              isBookmarked: widget.eventRx.value.isBookmarked,
            )
          : detail.event;
      setState(() {
        _status = detail.status;
        _viewCount = detail.viewCount;
        _loading = false;
      });
    } else {
      setState(() {
        _loading = false;
        _isGone = result is RequestFail && result.response?.statusCode == 404;
        _loadFailed = !_isGone;
      });
    }
  }

  // The list's copy of this event shows a guest's bookmark; the account's
  // own state replaces it, along with the tap that asked for login.
  @override
  void onSignedIn() {
    _bookmarkTouched = false;
    unawaited(_loadDetail());
  }

  Future<void> _toggleBookmark() async {
    if (_bookmarkBusy || !widget.eventRx.canToggleBookmark()) return;
    setState(() => _bookmarkBusy = true);
    try {
      _bookmarkTouched = true;
      HapticFeedback.mediumImpact();
      await widget.onBookmarkTap();
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  Future<void> _openUrl(String value, {bool inApp = false}) async {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      AppUtils.showSnackBar('링크를 열 수 없어요.');
      return;
    }
    try {
      final opened = await launchUrl(
        uri,
        mode: inApp
            ? LaunchMode.inAppBrowserView
            : LaunchMode.externalApplication,
      );
      if (!opened) AppUtils.showSnackBar('링크를 열 수 없어요.');
    } catch (_) {
      AppUtils.showSnackBar('링크를 열 수 없어요.');
    }
  }

  Future<void> _openOrganizer(String value) async {
    if (!Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      AppUtils.showSnackBar('링크를 열 수 없어요.');
      return;
    }
    await _openUrl(AppUtils.setDuitUtmSource(uri).toString());
  }

  @override
  Widget build(BuildContext context) {
    final layout = DuoLayoutData.of(context);
    final edge = layout.verticalBarEdge;
    final media = MediaQuery.of(context);
    final sideWidth = layout.sideBarWidth(media);
    final contentInsets = EdgeInsets.only(
      left: edge == 'left' ? sideWidth : media.padding.left,
      right: edge == 'right' ? sideWidth : media.padding.right,
    );
    final menu = Obx(
      () => EventActionsMenu(
        key: _actionsKey,
        event: widget.eventRx.value,
        bookmarkBusy: _bookmarkBusy,
        onBookmarkTap: _toggleBookmark,
      ),
    );
    return DuitDetailScaffold(
      title: const SizedBox.shrink(),
      actions: menu,
      onBack: AppUtils.back,
      extendBodyBehindAppBar: true,
      // Read the top padding the scaffold reserves for its app bar.
      body: Builder(
        builder: (context) => MediaQuery.removePadding(
          context: context,
          removeLeft: true,
          removeRight: true,
          child: Obx(() {
            final event = widget.eventRx.value;
            return Stack(
              fit: StackFit.expand,
              children: [
                DetailPageLayout(
                  contentInsets: contentInsets,
                  header: _notice(),
                  safeLeft: edge == 'left' ? sideWidth : media.padding.left,
                  poster: _poster(event),
                  actions: _bottomBar(event),
                  information: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          DetailTag(
                            event.typeName,
                            background: context.colors.mutedSurface,
                            foreground: context.colors.text,
                          ),
                          DetailTag(
                            _statusLabel(event),
                            background: context.colors.accentSurface,
                            foreground: context.colors.accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Text(
                        event.title,
                        style: TextStyle(
                          color: context.colors.text,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          height: 1.45,
                        ),
                      ),
                      if (event.host.knownName case final host?) ...[
                        const SizedBox(height: 9),
                        Text(
                          host,
                          style: TextStyle(
                            color: context.colors.muted,
                            fontSize: 14,
                          ),
                        ),
                      ],
                      EventFitBox(
                        event,
                        margin: const EdgeInsets.only(top: 20),
                      ),
                      const SizedBox(height: 28),
                      Divider(height: 1, color: context.colors.border),
                      const SizedBox(height: 23),
                      const DetailSectionHeading(
                        '일정 안내',
                        trailing: '한국 시간 (KST)',
                      ),
                      const SizedBox(height: 20),
                      DetailInfoRow(
                        icon: Icons.event_outlined,
                        label: '행사 일시',
                        value: _eventPeriod(event),
                      ),
                      const SizedBox(height: 22),
                      DetailInfoRow(
                        icon: Icons.schedule_outlined,
                        label: '신청 마감',
                        value: event.recruitmentEndAt == null
                            ? '주최 페이지에서 확인해 주세요'
                            : '${_dateTime(event.recruitmentEndAt!.seoulWallTime)}까지',
                        note: event.recruitmentStartAt == null
                            ? null
                            : '신청 시작 · ${_dateTime(event.recruitmentStartAt!.seoulWallTime)}',
                      ),
                      if (_contentResult?.availability !=
                          EventContentAvailability.unavailable) ...[
                        const SizedBox(height: 28),
                        Divider(height: 1, color: context.colors.border),
                        const SizedBox(height: 23),
                        const DetailSectionHeading('행사 내용'),
                        const SizedBox(height: 12),
                        _contentCard(event.id),
                      ],
                      if (event.host.knownName != null) ...[
                        const SizedBox(height: 28),
                        Divider(height: 1, color: context.colors.border),
                        const SizedBox(height: 23),
                        const DetailSectionHeading('주최 안내'),
                        const SizedBox(height: 14),
                        _hostCard(event),
                      ],
                      if (_viewCount != null) ...[
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Icon(
                              Icons.visibility_outlined,
                              size: 16,
                              color: context.colors.muted,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              '조회 $_viewCount',
                              style: TextStyle(
                                color: context.colors.muted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.colors.subtleSurface,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '자세한 내용과 신청은 주최 페이지에서 확인해 주세요.',
                          style: TextStyle(
                            color: context.colors.muted,
                            fontSize: 12,
                            height: 1.7,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_loading)
                  Positioned(
                    top: MediaQuery.paddingOf(context).top,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: context.colors.accent,
                    ),
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _poster(Event event) {
    final hasImage = AppUtils.isHttpUrl(event.thumbnail);
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: Builder(
        builder: (source) => Semantics(
          button: hasImage,
          label: hasImage ? '${event.title} 포스터 전체 보기' : '행사 포스터 없음',
          excludeSemantics: true,
          onTap: hasImage ? () => _showPoster(source, event) : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            excludeFromSemantics: true,
            onTap: hasImage ? () => _showPoster(source, event) : null,
            child: EventPosterImage(
              imageUrl: event.thumbnail,
              heroTag: _posterHeroTag,
            ),
          ),
        ),
      ),
    );
  }

  Widget _contentCard(int eventId) {
    final result = _contentResult;
    if (result?.availability == EventContentAvailability.available) {
      return AiSummaryCard(
        body: SelectableText(
          result!.body!,
          style: TextStyle(
            color: context.colors.text,
            fontSize: 14,
            height: 1.75,
          ),
        ),
        disclaimer: 'AI가 행사 자료를 바탕으로 정리한 내용으로, 일부 정보가 정확하지 않을 수 있어요. 신청 전 주최 페이지에서 확인해 주세요.',
      );
    }
    return AiSummaryFrame(
      child: result == null
          ? const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Flexible(child: Text('행사 내용을 불러오는 중이에요.')),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('행사 내용을 불러오지 못했어요.'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => _loadContent(eventId),
                      child: const Text('다시 시도'),
                    ),
                    TextButton.icon(
                      onPressed: () => _openUrl(
                        'https://www.dutyit.net/events/$eventId?openIn=web',
                        inApp: true,
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 17),
                      label: const Text('웹에서 보기'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  void _showPoster(BuildContext source, Event event) => EventPosterViewer.show(
    source,
    image: CachedNetworkImageProvider(event.thumbnail),
    title: event.title,
    host: event.host.knownName ?? '',
    heroTag: _posterHeroTag,
  );

  /// Why the page shows only what the list knew, and what to do about it.
  Widget? _notice() {
    if (!_isGone && !_loadFailed) return null;
    return MaterialBanner(
      content: Text(_isGone ? '더 이상 볼 수 없는 행사예요.' : '최신 행사 정보를 불러오지 못했어요.'),
      backgroundColor: context.colors.subtleSurface,
      actions: [
        TextButton(
          onPressed: _isGone ? AppUtils.back : _loadDetail,
          child: Text(_isGone ? '돌아가기' : '다시 시도'),
        ),
      ],
    );
  }

  Widget _bottomBar(Event event) => DetailActionBar(
    isBookmarked: event.isBookmarked,
    onBookmarkTap: _bookmarkBusy ? null : _toggleBookmark,
    label: '주최 페이지에서 자세히 보기',
    onPressed: () => _openOrganizer(event.uri),
  );

  Widget _hostCard(Event event) {
    return EventHostCard(
      host: event.host,
      onTap: event.host.id > 0
          ? () {
              Get.find<HomeViewController>().showHostEvents(event.host);
              Get.find<MainViewController>().changeTab(0);
              Get.until(
                (route) => route.settings.name == Routes.MAIN || route.isFirst,
              );
            }
          : null,
    );
  }

  String _statusLabel(Event event) {
    switch (_status) {
      case 'FINISHED':
        return '종료';
      case 'ACTIVE':
        final closed = event.recruitmentEndAt;
        return closed != null && AppUtils.daysUntilKstDate(closed) < 0
            ? '모집 마감 · 진행 중'
            : '진행 중';
      case 'EVENT_WAITING':
        return '시작 대기';
      case 'RECRUITING':
        final deadline = event.recruitmentEndAt;
        if (deadline == null) return '모집 중';
        final days = AppUtils.daysUntilKstDate(deadline);
        if (days < 0) return '신청 마감';
        return days == 0 ? '모집 중 · D-Day' : '모집 중 · D-$days';
      case 'RECRUITMENT_WAITING':
        return '모집 대기';
      case 'PENDING':
        return '승인 대기';
    }
    final end = event.finishesAt;
    return end != null && AppUtils.daysUntilKstDate(end) < 0 ? '종료' : '행사 안내';
  }

  String _dateTime(DateTime value) {
    final hour = value.hour.toString().padLeft(2, '0');
    final minute = value.minute.toString().padLeft(2, '0');
    return '${AppUtils.formatDateTime(value).replaceFirst('(', ' (')} $hour:$minute';
  }

  String _eventPeriod(Event event) {
    // 공모전·서포터즈처럼 모집 기간만 있는 행사. 신청 마감은 아래 줄에 나온다.
    if (!event.hasEventPeriod) return '별도 행사 일정 없음';
    final start = event.startAt!.seoulWallTime;
    final end = event.endAt?.seoulWallTime;
    if (end == null || start.isAtSameMomentAs(end)) return _dateTime(start);
    if (DateUtils.isSameDay(start, end)) {
      return '${_dateTime(start)} – ${end.hour.toString().padLeft(2, '0')}:${end.minute.toString().padLeft(2, '0')}';
    }
    return '${_dateTime(start)} – ${_dateTime(end)}';
  }
}
