import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_deep_link.dart';
import 'package:duty_it/app/modules/home/controllers/home_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_view_controller.dart';
import 'package:duty_it/app/modules/notifications/controllers/notifications_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/app_link_service.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/in_app_push_banner.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

/// Where a push leads, read from the data the server sends with it.
sealed class PushTarget {
  const PushTarget();

  /// The digest's `type`: several alarms at once, so the alarm list.
  static const digestType = 'subscription_digest';

  /// An alarm that names a page of the app opens that; one about an event, a
  /// posting or a volunteer program opens it; a digest opens the alarm list on
  /// the tab it is about. Anything else, such as a test push, only brings the
  /// app forward.
  static PushTarget? fromData(Map<String, dynamic> data) {
    if (WakePushTarget.types.contains(data['type'])) {
      return WakePushTarget.fromData(data);
    }
    if (AppLink.of(data['link'], type: data['type']) case final link?) {
      return LinkPushTarget(link);
    }
    // A program posted as a DU-IT event names the event too, for apps from
    // before volunteering had its own page.
    final programId = _id(data['volunteerProgramId']);
    if (programId != null) return VolunteerPushTarget(programId);
    final eventId = _id(data['eventId']);
    if (eventId != null) return EventPushTarget(eventId);
    final jobPostingId = _id(data['jobPostingId']);
    if (jobPostingId != null) return JobPushTarget(jobPostingId);
    if (data['type'] == digestType) {
      return NotificationsPushTarget(switch (data['tab']) {
        'job' => NotificationTab.job,
        'event' => NotificationTab.event,
        'volunteer' => NotificationTab.volunteer,
        _ => NotificationTab.all,
      });
    }
    return null;
  }
}

final class LinkPushTarget extends PushTarget {
  const LinkPushTarget(this.link);
  final AppLink link;

  @override
  bool operator ==(Object other) =>
      other is LinkPushTarget && other.link == link;

  @override
  int get hashCode => Object.hash(LinkPushTarget, link);
}

final class EventPushTarget extends PushTarget {
  const EventPushTarget(this.eventId);
  final int eventId;

  @override
  bool operator ==(Object other) =>
      other is EventPushTarget && other.eventId == eventId;

  @override
  int get hashCode => Object.hash(EventPushTarget, eventId);
}

final class JobPushTarget extends PushTarget {
  const JobPushTarget(this.jobPostingId);
  final int jobPostingId;

  @override
  bool operator ==(Object other) =>
      other is JobPushTarget && other.jobPostingId == jobPostingId;

  @override
  int get hashCode => Object.hash(JobPushTarget, jobPostingId);
}

final class VolunteerPushTarget extends PushTarget {
  const VolunteerPushTarget(this.programId);
  final int programId;

  @override
  bool operator ==(Object other) =>
      other is VolunteerPushTarget && other.programId == programId;

  @override
  int get hashCode => Object.hash(VolunteerPushTarget, programId);
}

final class NotificationsPushTarget extends PushTarget {
  const NotificationsPushTarget(this.tab);
  final NotificationTab tab;

  @override
  bool operator ==(Object other) =>
      other is NotificationsPushTarget && other.tab == tab;

  @override
  int get hashCode => Object.hash(NotificationsPushTarget, tab);
}

/// An alarm nobody has answered, which is to ring once more: somebody who gets
/// up at the same time asks for it, or a tablet takes over from the phone.
final class WakePushTarget extends PushTarget {
  const WakePushTarget(this.key, this.at, this.words);

  static const types = {_nudge, 'wake_ring'};
  static const _nudge = 'wake_nudge';

  static WakePushTarget? fromData(Map<String, dynamic> data) {
    final at = _id(data['ringsAt']);
    if (at == null) return null;
    return WakePushTarget(
      '${data['dutyDate']}:${data['kind']}',
      DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      '${data[data['type'] == _nudge ? 'title' : 'body'] ?? ''}',
    );
  }

  /// As the alarm is known on the phone.
  final String key;
  final DateTime at;

  /// Why it rings.
  final String words;

  @override
  bool operator ==(Object other) =>
      other is WakePushTarget &&
      other.key == key &&
      other.at == at &&
      other.words == words;

  @override
  int get hashCode => Object.hash(WakePushTarget, key, at, words);
}

/// FCM sends every data value as a string.
// FCM sends strings, widgets send integers. In particular, int.tryParse
// accepts hex and can turn an invalid alarm ID into a real mark-read call.
int? _id(Object? value) => switch (value) {
  int id => positiveLinkId(id.toString()),
  String text => positiveLinkId(text),
  _ => null,
};

/// Opens what a push is about when it is tapped, and tells about one that
/// comes while the app is open.
///
/// A push tapped on a cold start waits for the main screen, as an app link
/// does, so the screen it opens lands on top of the tabs rather than the
/// splash. A newer tap wins over an older one whose posting is still loading.
class PushNavigationService extends GetxService {
  PushNavigationService({
    Future<void> Function(int eventId)? openEvent,
    Future<RequestResult<JobPosting>> Function(int id)? fetchJob,
    void Function(JobPosting job)? showJob,
    void Function(int programId)? showVolunteer,
    void Function(NotificationTab tab)? showNotifications,
    void Function(AppLink link)? openLink,
    Future<void> Function(int alarmId)? markRead,
    void Function()? refreshIndicators,
    void Function(String message)? showError,
    void Function(InAppPush push)? showBanner,
    Future<bool> Function(WakePushTarget alarm)? ringAgain,
    bool? bannersInForeground,
  }) : _openEvent = openEvent ?? _openEventDetail,
       _fetchJob = fetchJob ?? _fetchJobPosting,
       _showJob = showJob ?? _showJobDetail,
       _showVolunteer = showVolunteer ?? _showVolunteerDetail,
       _showNotifications = showNotifications ?? _showNotificationList,
       _openLink = openLink ?? _openAppLink,
       _markRead = markRead ?? _markAlarmRead,
       _refreshIndicators = refreshIndicators ?? _refreshAlarmIndicators,
       _showError = showError ?? AppUtils.showSnackBar,
       _showBanner = showBanner ?? InAppPushBanner.show,
       _ringAgain = ringAgain ?? _ringAlarmAgain,
       // iOS shows a push itself while the app is open (see main.dart);
       // Android leaves that to the app.
       _bannersInForeground =
           bannersInForeground ??
           (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  final Future<void> Function(int) _openEvent;
  final Future<RequestResult<JobPosting>> Function(int) _fetchJob;
  final void Function(JobPosting) _showJob;
  final void Function(int) _showVolunteer;
  final void Function(NotificationTab) _showNotifications;
  final void Function(AppLink) _openLink;
  final Future<void> Function(int) _markRead;
  final void Function() _refreshIndicators;
  final void Function(String) _showError;
  final void Function(InAppPush) _showBanner;
  final Future<bool> Function(WakePushTarget) _ringAgain;
  final bool _bannersInForeground;

  bool _navigationReady = false;
  Map<String, dynamic>? _pending;
  int? _loadingJobId;
  int _request = 0;

  // Auth resets force-delete Get services; the push streams outlive them.
  static PushNavigationService ensureRegistered() =>
      Get.isRegistered<PushNavigationService>()
      ? Get.find<PushNavigationService>()
      : Get.put(PushNavigationService(), permanent: true);

  void markNavigationReady() {
    _navigationReady = true;
    final pending = _pending;
    _pending = null;
    if (pending != null) unawaited(open(pending));
  }

  /// Opens what a tapped push is about, and marks its alarm read.
  Future<void> open(Map<String, dynamic> data) async {
    if (!_navigationReady) {
      _pending = data;
      return;
    }
    final alarmId = _id(data['alarmId']);
    if (alarmId != null) unawaited(_markReadQuietly(alarmId));

    final target = PushTarget.fromData(data);
    if (target == null) return;
    switch (target) {
      case EventPushTarget(:final eventId):
        _cancelPendingJob();
        await _openEvent(eventId);
      case JobPushTarget(:final jobPostingId):
        await _openJob(jobPostingId);
      case VolunteerPushTarget(:final programId):
        _cancelPendingJob();
        _showVolunteer(programId);
      case NotificationsPushTarget(:final tab):
        _cancelPendingJob();
        _showNotifications(tab);
      case LinkPushTarget(:final link):
        _cancelPendingJob();
        if (_isAboutHelp(link)) WakeHelp.current?.hear(data);
        _openLink(link);
      case WakePushTarget():
        _cancelPendingJob();
        // Where nothing rings, the times are still there to see.
        if (!await _ringAgain(target)) _openLink(const WakeAlarmsLink());
    }
  }

  /// A push that came while the app is open: the bell's dot catches up, and
  /// on Android, which does not show it, a banner offers to open it.
  void receiveInForeground({
    String? title,
    String? body,
    required Map<String, dynamic> data,
  }) {
    final target = PushTarget.fromData(data);
    if (target is WakePushTarget) return unawaited(_ringAgain(target));
    _refreshIndicators();
    final isAboutFriends = target is LinkPushTarget && target.link.isOfFriends;
    if (isAboutFriends) unawaited(FriendService.current?.refresh());
    final isAboutHelp = target is LinkPushTarget && _isAboutHelp(target.link);
    if (isAboutHelp) WakeHelp.current?.hear(data);
    final posting = switch (target) {
      LinkPushTarget(link: CandidacyLink(:final posting)) => posting,
      _ => null,
    };
    if (!_bannersInForeground || !_navigationReady) return;
    if ((title ?? '').trim().isEmpty && (body ?? '').trim().isEmpty) return;
    _showBanner(
      InAppPush(
        title: title?.trim() ?? '',
        body: [
          body?.trim() ?? '',
          // Only the phone knows it, and it is what the results go by.
          if (CandidacyBook.current?.examNumbers.value[posting]
              case final number?)
            '수험번호 $number',
        ].where((text) => text.isNotEmpty).join(' · '),
        kind: switch (target) {
          _ when isAboutFriends => InAppPushKind.friends,
          _ when isAboutHelp || target == _alarms => InAppPushKind.wake,
          _ when posting != null => InAppPushKind.job,
          JobPushTarget() => InAppPushKind.job,
          EventPushTarget() => InAppPushKind.event,
          VolunteerPushTarget() => InAppPushKind.volunteer,
          NotificationsPushTarget(tab: NotificationTab.job) =>
            InAppPushKind.job,
          NotificationsPushTarget(tab: NotificationTab.volunteer) =>
            InAppPushKind.volunteer,
          _ => InAppPushKind.general,
        },
        onOpen: () => unawaited(open(data)),
      ),
    );
  }

  static const _alarms = LinkPushTarget(WakeAlarmsLink());

  /// Whether it is about who wakes whom.
  static bool _isAboutHelp(AppLink link) =>
      link is WakeRequestsLink || link is WakeHelperLink;

  Future<void> _markReadQuietly(int alarmId) async {
    try {
      await _markRead(alarmId);
    } catch (_) {
      // The alarm list marks it read on the next visit anyway.
    }
    _refreshIndicators();
  }

  void _cancelPendingJob() {
    _request++;
    _loadingJobId = null;
  }

  Future<void> _openJob(int id) async {
    if (_loadingJobId == id) return;
    final request = ++_request;
    _loadingJobId = id;
    try {
      final result = await _fetchJob(id);
      // A newer tap takes precedence over an earlier, slower request.
      if (request != _request) return;
      if (result is RequestSuccess<JobPosting>) {
        _showJob(result.data);
      } else {
        _showError('채용공고를 찾을 수 없어요. 마감되었거나 내려간 공고일 수 있어요.');
      }
    } catch (_) {
      if (request == _request) {
        _showError('채용공고를 불러오지 못했어요. 다시 시도해 주세요.');
      }
    } finally {
      if (request == _request) _loadingJobId = null;
    }
  }

  @override
  void onClose() {
    _request++;
    _navigationReady = false;
    super.onClose();
  }

  static Future<void> _openEventDetail(int eventId) =>
      EventDeepLinkService.ensureRegistered().openEvent(eventId);

  static Future<RequestResult<JobPosting>> _fetchJobPosting(int id) =>
      Get.find<ApiClient>().getJobPostingDetail(id);

  static void _showJobDetail(JobPosting job) {
    // Over another posting's page too: each page has its own controller.
    Get.toNamed(
      Routes.JOB_DETAIL,
      arguments: {'jobRx': job.obs, 'loaded': true},
      preventDuplicates: false,
    );
  }

  // Its page loads the program, whose push names only its id.
  static void _showVolunteerDetail(int programId) {
    Get.toNamed(
      Routes.VOLUNTEER_DETAIL,
      arguments: {'programId': programId},
      preventDuplicates: false,
    );
  }

  static Future<bool> _ringAlarmAgain(WakePushTarget alarm) async =>
      await WakeKeeper.current?.ringAgain(alarm.key, alarm.at, alarm.words) ??
      false;

  static void _openAppLink(AppLink link) =>
      AppLinkService.ensureRegistered().open(link);

  static void _showNotificationList(NotificationTab tab) {
    // An alarm list already open, under the pages opened from it, is the
    // one to show: a second copy would share its controller and its tab.
    if (Get.currentRoute != Routes.NOTIFICATIONS &&
        Get.isRegistered<NotificationsViewController>()) {
      Get.until(
        (route) => route.settings.name == Routes.NOTIFICATIONS || route.isFirst,
      );
    }
    if (Get.currentRoute == Routes.NOTIFICATIONS &&
        Get.isRegistered<NotificationsViewController>()) {
      final notifications = Get.find<NotificationsViewController>();
      notifications.selectTab(tab);
      unawaited(notifications.refreshNotificationList());
      return;
    }
    Get.toNamed(Routes.NOTIFICATIONS, arguments: {'tab': tab});
  }

  static Future<void> _markAlarmRead(int alarmId) async {
    if (!Get.isRegistered<AuthService>() ||
        !Get.find<AuthService>().isLoggined() ||
        !Get.isRegistered<ApiClient>()) {
      return;
    }
    await Get.find<ApiClient>().readNotification(alarmId);
  }

  static void _refreshAlarmIndicators() {
    if (Get.isRegistered<HomeViewController>()) {
      unawaited(Get.find<HomeViewController>().checkNewNotification());
    }
    if (Get.isRegistered<JobViewController>()) {
      unawaited(Get.find<JobViewController>().checkNewNotification());
    }
    if (Get.currentRoute == Routes.NOTIFICATIONS &&
        Get.isRegistered<NotificationsViewController>()) {
      unawaited(
        Get.find<NotificationsViewController>().refreshNotificationList(),
      );
    }
  }
}
