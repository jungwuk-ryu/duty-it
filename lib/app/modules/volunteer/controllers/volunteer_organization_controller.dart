import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/bookmark_changes.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/alert_reach.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/volunteer_bookmarks.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// An organization's page: who it is, the alert for its new programs, and
/// the programs it posted.
class VolunteerOrganizationController extends GetxController {
  VolunteerOrganizationController(
    VolunteerOrganizationRef organization, {
    bool Function()? signedIn,
    void Function(String message, {Widget? mainButton})? showMessage,
    Future<PermissionStatus> Function()? requestPermission,
    bool Function()? pushTurnedOff,
    void Function(String name, Map<String, Object> parameters)? log,
  }) : organization = VolunteerOrganization(
         id: organization.id,
         name: organization.name,
       ).obs,
       _signedIn = signedIn ?? (() => Get.find<AuthService>().isLoggined()),
       _showMessage = showMessage ?? AppUtils.showSnackBar,
       _requestPermission =
           requestPermission ?? (() => Permission.notification.request()),
       _pushTurnedOff = pushTurnedOff ?? AlertReach.appPushTurnedOff,
       _log = log ?? _logAnalytics;

  final bool Function() _signedIn;
  final void Function(String, {Widget? mainButton}) _showMessage;
  final Future<PermissionStatus> Function() _requestPermission;
  final bool Function() _pushTurnedOff;
  final void Function(String, Map<String, Object>) _log;

  /// The page for the organization the route was opened with.
  static VolunteerOrganizationController? fromArguments(Object? arguments) {
    if (arguments is! Map) return null;
    final organization = arguments['organization'];
    if (organization is VolunteerOrganizationRef && organization.id > 0) {
      return VolunteerOrganizationController(organization);
    }
    return null;
  }

  static final Set<VolunteerOrganizationController> _open = {};

  /// A bookmark changed elsewhere, shown on every open organization page.
  static void applyBookmarkEverywhere(int programId, bool isBookmarked) {
    for (final page in _open) {
      page._bookmarkChanges.add(programId, isBookmarked);
      for (final programRx in page.programs) {
        if (programRx.value.id != programId) continue;
        programRx.value = programRx.value.copyWith(isBookmarked: isBookmarked);
      }
    }
  }

  /// Alerts were changed on another screen, such as the alert settings:
  /// open pages catch up with the server.
  static void alertsChanged() {
    for (final page in [..._open]) {
      unawaited(page.load());
    }
  }

  final Rx<VolunteerOrganization> organization;
  final RxList<Rx<VolunteerProgram>> programs = <Rx<VolunteerProgram>>[].obs;
  final _bookmarkChanges = BookmarkChanges();

  /// The person's alert for this organization's new programs.
  final RxnInt subscriptionId = RxnInt();
  final RxBool isAlertBusy = false.obs;

  // Alert changes made here, so a page asked for before one cannot undo it.
  int _alertChanges = 0;

  bool get hasAlert => subscriptionId.value != null;

  final RxBool isLoading = false.obs;
  final RxBool hasLoaded = false.obs;
  final RxBool loadFailed = false.obs;

  List<Rx<VolunteerProgram>> get openPrograms => [
    for (final program in programs)
      if (program.value.status != VolunteerStatus.closed) program,
  ];

  List<Rx<VolunteerProgram>> get pastPrograms => [
    for (final program in programs)
      if (program.value.status == VolunteerStatus.closed) program,
  ];

  @override
  void onInit() {
    super.onInit();
    _open.add(this);
    unawaited(load());
  }

  @override
  void onClose() {
    _open.remove(this);
    super.onClose();
  }

  Future<void> load() async {
    if (isLoading.value) return;
    isLoading.value = true;
    loadFailed.value = false;
    final alertChanges = _alertChanges;
    _bookmarkChanges.restart();
    try {
      final result = await Get.find<ApiClient>().getVolunteerOrganization(
        organization.value.id,
      );
      if (isClosed) return;
      if (result is RequestSuccess<VolunteerOrganizationDetail>) {
        final detail = result.data;
        organization.value = detail.organization;
        if (alertChanges == _alertChanges) {
          subscriptionId.value = detail.subscriptionId;
        }
        programs.assignAll([
          for (final program in detail.programs)
            _bookmarkChanges.volunteer(program).obs,
        ]);
        hasLoaded.value = true;
      } else {
        loadFailed.value = true;
      }
    } catch (_) {
      if (!isClosed) loadFailed.value = true;
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  /// Turns the alert for the organization's new programs on or off.
  Future<void> toggleAlert() async {
    if (isAlertBusy.value) return;
    if (!_signedIn()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    isAlertBusy.value = true;
    final id = organization.value.id;
    final name = organization.value.name.isEmpty
        ? '이 기관'
        : organization.value.name;
    try {
      final api = Get.find<ApiClient>();
      final saved = subscriptionId.value;
      if (saved != null) {
        final result = await api.deleteSubscription(saved);
        if (isClosed) return;
        if (result is RequestSuccess<bool> && result.data) {
          _alertChanges++;
          subscriptionId.value = null;
          unawaited(HapticFeedback.lightImpact());
          _showMessage('$name 새 봉사 알림을 껐어요.');
          _log('volunteer_organization_alert_off', {'organization_id': id});
          return;
        }
        // Turned off elsewhere, perhaps, such as in the alert settings.
        await load();
        if (isClosed) return;
        _showMessage(
          hasAlert ? '알림을 끄지 못했어요. 다시 시도해 주세요.' : '$name 새 봉사 알림은 이미 꺼져 있어요.',
        );
        return;
      }

      final result = await api.createSubscription(
        NotificationSubscriptionDraft(
          type: NotificationSubscriptionType.volunteerOrganization,
          volunteerOrganization: VolunteerOrganizationRef(id: id, name: name),
          eligibility: await _alertEligibility(api),
        ),
      );
      if (isClosed) return;
      if (result is! RequestSuccess<NotificationSubscription>) {
        // Turned on elsewhere, perhaps: show what the server has.
        await load();
        if (isClosed || hasAlert) return;
        _showMessage(
          (result as RequestFail).serverFail?.message ??
              '알림을 켜지 못했어요. 다시 시도해 주세요.',
        );
        return;
      }
      _alertChanges++;
      subscriptionId.value = result.data.id;
      unawaited(HapticFeedback.mediumImpact());
      _log('volunteer_organization_alert_on', {'organization_id': id});
      await AlertReach.confirm(
        reached: '$name에 새 봉사가 올라오면 알려드릴게요.',
        requestPermission: _requestPermission,
        pushTurnedOff: _pushTurnedOff,
        showMessage: _showMessage,
      );
    } finally {
      if (!isClosed) isAlertBusy.value = false;
    }
  }

  /// Who the alert is for: whom the person's other volunteer alerts are
  /// for, or before any, whom they filter the feed for.
  static Future<VolunteerEligibility> _alertEligibility(ApiClient api) async {
    try {
      final result = await api.getSubscriptions();
      if (result is RequestSuccess<List<NotificationSubscription>>) {
        final saved = result.data
            .where((subscription) => subscription.type.isVolunteer)
            .volunteerEligibility;
        if (saved != null) return saved;
      }
    } catch (_) {}
    return VolunteerFilterService.chosenEligibility;
  }

  static void _logAnalytics(String name, Map<String, Object> parameters) {
    unawaited(
      FirebaseAnalytics.instance
          .logEvent(name: name, parameters: parameters)
          .catchError((_) {}),
    );
  }

  Future<void> toggleBookmark(Rx<VolunteerProgram> programRx) =>
      VolunteerBookmarks.toggle(programRx);

  // The program's page leads back here rather than to a second copy.
  void openProgram(Rx<VolunteerProgram> programRx) => Get.toNamed(
    Routes.VOLUNTEER_DETAIL,
    arguments: {
      'programRx': programRx,
      'organizationContext': organization.value.id,
    },
    preventDuplicates: false,
  );
}
