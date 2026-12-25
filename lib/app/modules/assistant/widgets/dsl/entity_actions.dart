import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/utils/event_actions.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/widget_dsl/widget_document.dart';
import 'package:duty_it/app/modules/assistant/widgets/assistant_markdown.dart';
import 'package:duty_it/app/modules/assistant/widgets/dsl/entity_item.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_view.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/push_navigation_service.dart';
import 'package:duty_it/app/widgets/device_calendar_save.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// What the chat does with the items its answers show: opening them,
/// bookmarking them and saving them to the calendar, the way the rest of the
/// app does.
abstract final class AssistantEntities {
  /// The kinds of item this app opens and bookmarks.
  static const kinds = {'event', 'job', 'company', 'volunteer'};

  /// The pages a widget can open, by the names the server gives them.
  static const pages = {
    'home',
    'events',
    'jobs',
    'volunteers',
    'bookmarks',
    'calendar',
    'notifications',
    'alerts',
    'settings',
    'assistant_memory',
  };

  /// What to say when something comes from a newer server.
  static const openLater = '앱을 업데이트하면 열 수 있어요.';

  /// Items whose bookmark is changing now.
  static final busy = <String>{}.obs;

  static Company _company(EntityItem item) => Company(
    id: item.id,
    name: item.title,
    industry: asText(item.data['industry']) ?? '',
    size: asText(item.data['size']) ?? '',
    address: asText(item.data['address']) ?? '',
    homepage: asText(item.data['homepage']) ?? '',
    employeeCount: companyEmployees(asInt(item.data['employees'])),
    activeJobPostingCount: asInt(item.data['activeJobPostingCount']),
    isBookmarked: item.bookmarkedThen,
  );

  /// The bookmark as it is now: changed since the answer, or as it was then.
  /// Read in builds, so that they follow it.
  static bool isBookmarked(EntityItem item) {
    if (item.kind == 'company') {
      return CompanyService.ensureRegistered().isBookmarked(_company(item));
    }
    return AssistantService.current?.bookmarks[item.ref.key] ??
        item.bookmarkedThen;
  }

  /// Bookmarks [item], or takes its bookmark away, as the user sees it now.
  static Future<void> toggleBookmark(
    EntityItem item, {
    required ShowToast toast,
  }) async {
    final key = item.ref.key;
    if (item.kind == 'company') {
      final now = await CompanyService.ensureRegistered().toggleBookmark(
        _company(item),
        offerAlert: false,
      );
      if (now != null) {
        toast(now ? '북마크에 저장했어요' : '북마크에서 뺐어요', done: true);
      }
      return;
    }
    if (!busy.add(key)) return;
    final want = !isBookmarked(item);
    unawaited(HapticFeedback.lightImpact());
    // Shown at once, and settled by what the server says.
    AssistantService.noteBookmark(key, want);
    try {
      var result = await _toggle(item);
      // The answer's copy was out of date, so the toggle went the other
      // way: once more brings it where the user meant.
      if (result is RequestSuccess<bool> && result.data != want) {
        result = await _toggle(item);
      }
      if (result is RequestSuccess<bool>) {
        final now = result.data;
        switch (item.kind) {
          case 'event':
            BookmarkSync.event(item.id, now);
          case 'job':
            BookmarkSync.job(item.id, now);
          case 'volunteer':
            BookmarkSync.volunteer(item.id, now);
        }
        AssistantService.noteBookmark(key, now);
        toast(
          now ? '북마크에 저장했어요' : '북마크에서 뺐어요',
          done: true,
          action: now ? null : '되돌리기',
          onAction: now
              ? null
              : () => unawaited(toggleBookmark(item, toast: toast)),
        );
        return;
      }
      AssistantService.noteBookmark(key, !want);
      toast(
        (result as RequestFail).serverFail?.message ??
            '북마크를 바꾸지 못했어요. 다시 눌러 주세요.',
      );
    } catch (_) {
      AssistantService.noteBookmark(key, !want);
      toast('북마크를 바꾸지 못했어요. 다시 눌러 주세요.');
    } finally {
      busy.remove(key);
    }
  }

  static Future<RequestResult<bool>> _toggle(EntityItem item) {
    final api = Get.find<ApiClient>();
    return switch (item.kind) {
      'event' => api.toggleBookmark(item.id),
      'job' => api.toggleJobBookmark(item.id),
      'volunteer' => api.toggleVolunteerBookmark(item.id),
      _ => Future.value(RequestFail(null)),
    };
  }

  /// Opens the item's own page in the app. One of a kind from a newer
  /// server has none here, and [toast] says so.
  static void open(EntityItem item, {ShowToast? toast}) {
    unawaited(HapticFeedback.selectionClick());
    if (!kinds.contains(item.kind)) {
      toast?.call(openLater);
      return;
    }
    switch (item.kind) {
      case 'event':
        unawaited(EventDeepLinkService.ensureRegistered().openEvent(item.id));
      case 'job':
        unawaited(
          PushNavigationService.ensureRegistered().open({
            'jobPostingId': item.id,
          }),
        );
      case 'volunteer':
        Get.toNamed(
          Routes.VOLUNTEER_DETAIL,
          arguments: {'programId': item.id},
          preventDuplicates: false,
        );
      case 'company':
        unawaited(CompanyDetailView.open(_company(item)));
    }
  }

  /// Opens where the item was first posted.
  static Future<void> openSource(
    EntityItem item, {
    required ShowToast toast,
  }) async {
    final url = item.sourceUrl;
    if (url == null) {
      // The app's own page links to it when there is one.
      open(item, toast: toast);
      return;
    }
    await openLink(url, toast: toast);
  }

  /// Opens a link in an answer: a web page, or an item its text names by
  /// its ref, as `job:12`, with what [find] knows of it.
  static Future<void> openLink(
    String url, {
    required ShowToast toast,
    Map<String, dynamic>? Function(String ref)? find,
  }) async {
    final ref = isRefLink(url) ? EntityRef.parse(url) : null;
    if (ref != null) {
      open(EntityItem(ref, find?.call(url) ?? const {}), toast: toast);
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !uri.hasAuthority ||
        (uri.scheme != 'https' && uri.scheme != 'http')) {
      toast('링크를 열 수 없어요.');
      return;
    }
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      if (!opened) toast('링크를 열 수 없어요.');
    } catch (_) {
      toast('링크를 열 수 없어요.');
    }
  }

  /// Saves an event, or a job's deadline, to the phone's calendar.
  static Future<void> addToCalendar(
    BuildContext context,
    EntityItem item, {
    required ShowToast toast,
  }) async {
    final draft = _draft(item);
    if (draft == null) {
      toast(
        item.kind == 'job' ? '마감일이 없어 캘린더에 넣을 수 없어요.' : '일시가 없어 캘린더에 넣을 수 없어요.',
      );
      return;
    }
    final result = await DeviceCalendarSave.save(
      Navigator.of(context, rootNavigator: true).context,
      id: item.kind == 'event' ? item.id.toString() : item.ref.key,
      draft: draft,
      noun: item.kind == 'job' ? '마감일' : '일정',
    );
    switch (result.outcome) {
      case DeviceCalendarOutcome.saved || DeviceCalendarOutcome.alreadySaved:
        final eventId = result.eventId!;
        toast(
          result.outcome == DeviceCalendarOutcome.saved
              ? '캘린더에 추가했어요'
              : '이미 캘린더에 있어요',
          done: true,
          action: '보기',
          onAction: () async {
            try {
              await DeviceCalendarSave.show(eventId);
            } catch (_) {
              toast('기기 캘린더 앱에서 확인해 주세요.');
            }
          },
        );
      case DeviceCalendarOutcome.failed:
        toast('캘린더에 저장하지 못했어요. 권한과 캘린더를 확인해 주세요.');
      case DeviceCalendarOutcome.declined:
        break;
    }
  }

  static EventCalendarDraft? _draft(EntityItem item) {
    final data = item.data;
    switch (item.kind) {
      case 'event':
        final start = parseEventTimestamp(asText(data['startAt']));
        if (start == null) return null;
        final end = parseEventTimestamp(asText(data['endAt']));
        final host = asText(data['host']);
        return EventCalendarDraft(
          title: item.title,
          description: [
            if (host != null && host.isNotEmpty) '주최: $host',
            '행사 상세: ${eventShareUrl(item.id)}',
          ].join('\n'),
          start: start,
          end: end != null && end.isAfter(start)
              ? end
              : start.add(const Duration(hours: 1)),
        );
      case 'job':
        final raw = asText(data['deadline']);
        final deadline = parseEventTimestamp(raw);
        if (deadline == null) return null;
        // A date alone closes at the end of the day: the morning before
        // leaves time to apply.
        final dateOnly = !raw!.contains(RegExp('[Tt ]'));
        final end = dateOnly
            ? deadline.add(const Duration(hours: 10))
            : deadline;
        final company = item.companyName;
        final web = asText(data['webUrl']);
        return EventCalendarDraft(
          title: '[마감] ${item.title}',
          description: [
            if (company != null) '기관: $company',
            if (web != null && web.startsWith('https://')) '공고: $web',
          ].join('\n'),
          start: end.subtract(const Duration(hours: 1)),
          end: end,
        );
      case 'volunteer':
        final start = parseEventTimestamp(asText(data['activityStartDate']));
        if (start == null) return null;
        final end = parseEventTimestamp(asText(data['activityEndDate']));
        final from = start.add(const Duration(hours: 9));
        return EventCalendarDraft(
          title: item.title,
          description: asText(data['organizationName']) ?? '',
          start: from,
          end: end != null && end.isAfter(start)
              ? end.add(const Duration(hours: 18))
              : from.add(const Duration(hours: 9)),
        );
    }
    return null;
  }

  /// Opens one of the app's pages, by the name a widget gives it.
  static void openPage(String page) {
    switch (page) {
      case 'home' || 'events':
        MainViewController.showTab(0);
        if (Get.isRegistered<HomeViewController>()) {
          final home = Get.find<HomeViewController>();
          if (page == 'events' && home.feed != HomeFeed.event) {
            home.feed = HomeFeed.event;
          }
        }
      case 'volunteers':
        MainViewController.showTab(0);
        if (Get.isRegistered<HomeViewController>()) {
          Get.find<HomeViewController>().showVolunteerFeed();
        }
      case 'jobs':
        MainViewController.showTab(1);
      case 'bookmarks':
        MainViewController.showTab(2);
      case 'calendar':
        MainViewController.showTab(3);
      case 'notifications':
        Get.toNamed(Routes.NOTIFICATIONS);
      case 'alerts':
        Get.toNamed(Routes.NOTIFICATION_SETTINGS);
      case 'settings':
        Get.toNamed(Routes.SETTINGS);
      case 'assistant_memory':
        Get.toNamed(Routes.ASSISTANT_MEMORY);
    }
  }
}
