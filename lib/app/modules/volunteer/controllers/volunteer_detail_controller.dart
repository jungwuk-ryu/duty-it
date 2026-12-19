import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/models/volunteer_program_detail.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_content_service.dart';
import 'package:duty_it/app/services/volunteer_bookmarks.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

/// Where the page's main button leads.
sealed class VolunteerApplyPlan {
  const VolunteerApplyPlan();
}

/// The page is still asking for the program's links.
class VolunteerApplyLoading extends VolunteerApplyPlan {
  const VolunteerApplyLoading();
}

/// One page to apply on, or to read the posting at once it closed.
class VolunteerApplyLink extends VolunteerApplyPlan {
  const VolunteerApplyLink(this.url, {this.source, this.viaOrganizer = false});

  final String url;
  final VolunteerSource? source;

  /// The DU-IT event's organizer page rather than a portal's posting.
  final bool viaOrganizer;
}

/// Sessions open on several dates: the person picks one on the page.
class VolunteerApplyChooseSession extends VolunteerApplyPlan {
  const VolunteerApplyChooseSession();
}

class VolunteerApplyNone extends VolunteerApplyPlan {
  const VolunteerApplyNone();
}

/// One volunteer program's page. A page opened from a list shares the
/// list's copy, so a bookmark changes both.
class VolunteerDetailController extends GetxController {
  VolunteerDetailController({
    required this.programRx,
    bool hasProgram = true,
    VolunteerProgramDetail? detail,
    EventContentService? contentService,
    this._analytics,
    this.organizationContext,
  }) : hasProgram = hasProgram.obs,
       _detail = Rxn(detail),
       _contentService = contentService ?? EventContentService();

  /// The page for what the route was opened with: a list's copy of the
  /// program, the program, or its id alone, as an alert gives it.
  static VolunteerDetailController? fromArguments(Object? arguments) {
    if (arguments is! Map) return null;
    final context = arguments['organizationContext'];
    final organizationContext = context is int ? context : null;
    final programRx = arguments['programRx'];
    if (programRx is Rx<VolunteerProgram>) {
      return VolunteerDetailController(
        programRx: programRx,
        organizationContext: organizationContext,
      );
    }
    final program = arguments['program'];
    if (program is VolunteerProgram) {
      return VolunteerDetailController(
        programRx: program.obs,
        organizationContext: organizationContext,
      );
    }
    final id = arguments['programId'];
    if (id is int && id > 0) {
      return VolunteerDetailController(
        programRx: VolunteerProgram(
          id: id,
          title: '',
          organization: const VolunteerOrganizationRef(id: 0, name: ''),
          category: VolunteerCategory.other,
          status: VolunteerStatus.unknown,
        ).obs,
        hasProgram: false,
      );
    }
    return null;
  }

  static final Set<VolunteerDetailController> _open = {};

  /// A bookmark changed elsewhere, shown on every open page of the program.
  static void applyBookmarkEverywhere(int programId, bool isBookmarked) {
    for (final page in _open) {
      if (page.program.id != programId) continue;
      page.programRx.value = page.program.copyWith(isBookmarked: isBookmarked);
    }
  }

  final Rx<VolunteerProgram> programRx;
  VolunteerProgram get program => programRx.value;

  /// The organization whose page opened this program, if one did.
  final int? organizationContext;

  /// Opens the organization's page, or goes back to it if it opened this
  /// one, so that the two pages do not pile up on each other.
  void openOrganization() {
    final organization = program.organization;
    if (organization.id <= 0) return;
    if (organizationContext == organization.id) {
      Get.back();
      return;
    }
    Get.toNamed(
      Routes.VOLUNTEER_ORGANIZATION,
      arguments: {'organization': organization},
      preventDuplicates: false,
    );
  }

  /// False while a page opened by id alone waits for the program.
  final RxBool hasProgram;

  final Rxn<VolunteerProgramDetail> _detail;
  VolunteerProgramDetail? get detail => _detail.value;

  final RxBool isLoading = false.obs;
  final RxBool loadFailed = false.obs;

  /// The program was taken down: it is no longer served.
  final RxBool isGone = false.obs;

  final EventContentService _contentService;
  final FirebaseAnalytics? _analytics;
  FirebaseAnalytics get _analyticsOrDefault =>
      _analytics ?? FirebaseAnalytics.instance;

  /// What AI wrote about the DU-IT event posted as this program, for a
  /// program that has no summary of its own.
  final Rxn<EventContentResult> eventContent = Rxn();

  final RxBool bookmarkBusy = false.obs;

  @override
  void onInit() {
    super.onInit();
    _open.add(this);
    unawaited(
      _analyticsOrDefault
          .logSelectContent(contentType: 'volunteer', itemId: '${program.id}')
          .catchError((_) {}),
    );
    if (detail == null) {
      unawaited(load());
    } else {
      _loadEventContent();
    }
  }

  @override
  void onClose() {
    _open.remove(this);
    _contentService.close();
    super.onClose();
  }

  Future<void> load() async {
    if (isLoading.value) return;
    isLoading.value = true;
    loadFailed.value = false;
    // A bookmark toggled while the page loads is newer than the response.
    final bookmarkedBefore = program.isBookmarked;
    var bookmarkTouched = false;
    final bookmarkChanges = programRx.listen((value) {
      if (value.isBookmarked != bookmarkedBefore) bookmarkTouched = true;
    });
    try {
      final result = await Get.find<ApiClient>().getVolunteerDetail(program.id);
      if (isClosed) return;
      if (result is RequestSuccess<VolunteerProgramDetail>) {
        final loaded = result.data;
        final fresh = bookmarkTouched
            ? loaded.program.copyWith(isBookmarked: program.isBookmarked)
            : loaded.program;
        programRx.value = fresh;
        _detail.value = loaded.withProgram(fresh);
        hasProgram.value = true;
        _loadEventContent();
      } else if (result is RequestFail && result.response?.statusCode == 404) {
        isGone.value = true;
      } else {
        loadFailed.value = true;
      }
    } catch (_) {
      if (!isClosed) loadFailed.value = true;
    } finally {
      await bookmarkChanges.cancel();
      if (!isClosed) isLoading.value = false;
    }
  }

  void _loadEventContent() {
    final eventId = detail?.event?.id ?? program.eventId;
    if (detail?.ai != null || eventId == null || eventContent.value != null) {
      return;
    }
    unawaited(
      _contentService.fetch(eventId).then((result) {
        if (!isClosed) eventContent.value = result;
      }),
    );
  }

  Future<void> toggleBookmark() async {
    if (bookmarkBusy.value || !hasProgram.value) return;
    bookmarkBusy.value = true;
    try {
      await VolunteerBookmarks.toggle(programRx, analytics: _analytics);
    } finally {
      if (!isClosed) bookmarkBusy.value = false;
    }
  }

  /// The sessions people can apply to now, each with a link that opens.
  List<VolunteerSession> get applicableSessions => [
    for (final session in detail?.openSessions ?? const <VolunteerSession>[])
      if (AppUtils.isHttpUrl(session.applyUrl)) session,
  ];

  VolunteerApplyPlan get applyPlan {
    final detail = this.detail;
    if (detail == null) {
      return loadFailed.value || isGone.value
          ? const VolunteerApplyNone()
          : const VolunteerApplyLoading();
    }
    final open = applicableSessions;
    if (open.length > 1) return const VolunteerApplyChooseSession();
    if (open.length == 1) {
      return VolunteerApplyLink(
        open.single.applyUrl,
        source: open.single.source,
      );
    }
    final eventUri = detail.event?.uri.trim() ?? '';
    if (AppUtils.isHttpUrl(eventUri)) {
      return VolunteerApplyLink(eventUri, viaOrganizer: true);
    }
    for (final session in detail.sessions) {
      if (AppUtils.isHttpUrl(session.applyUrl)) {
        return VolunteerApplyLink(session.applyUrl, source: session.source);
      }
    }
    return const VolunteerApplyNone();
  }

  /// The link a share or copy hands on: the posting people apply through.
  Uri? get shareLink {
    final url = switch (applyPlan) {
      VolunteerApplyLink(:final url) => url,
      VolunteerApplyChooseSession() => applicableSessions.first.applyUrl,
      _ => null,
    };
    return url == null ? null : Uri.tryParse(url);
  }

  Future<void> openApplyLink(VolunteerApplyLink plan) =>
      plan.viaOrganizer ? _openOrganizer(plan.url) : openPortal(plan.url);

  /// A portal's posting, inside the app.
  Future<void> openPortal(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !AppUtils.isHttpUrl(url)) {
      AppUtils.showSnackBar('신청 페이지를 열 수 없어요.');
      return;
    }
    unawaited(
      _analyticsOrDefault
          .logEvent(
            name: 'volunteer_apply_open',
            parameters: {'program_id': '${program.id}', 'host': uri.host},
          )
          .catchError((_) {}),
    );
    await _launch(uri, LaunchMode.inAppBrowserView);
  }

  // As on an event's page, the organizer's page asks for an account first.
  Future<void> _openOrganizer(String url) async {
    if (!Get.find<AuthService>().isLoggined()) {
      Get.toNamed(Routes.LOGIN);
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !AppUtils.isHttpUrl(url)) {
      AppUtils.showSnackBar('링크를 열 수 없어요.');
      return;
    }
    await _launch(
      AppUtils.setDuitUtmSource(uri),
      LaunchMode.externalApplication,
    );
  }

  /// Calls the organization's own number.
  Future<void> call(String phone) async {
    final number = dialableNumber(phone);
    if (number == null) {
      AppUtils.showSnackBar('전화를 걸 수 없는 번호예요.');
      return;
    }
    await _launch(Uri(scheme: 'tel', path: number), LaunchMode.platformDefault);
  }

  /// The digits of [phone] a dialer takes, or null when it is no number.
  @visibleForTesting
  static String? dialableNumber(String phone) {
    final number = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final digits = number.replaceAll('+', '');
    if (digits.length < 7 || digits.length > 15) return null;
    if (number.lastIndexOf('+') > 0) return null;
    return number;
  }

  Future<void> _launch(Uri uri, LaunchMode mode) async {
    try {
      if (!await launchUrl(uri, mode: mode)) {
        AppUtils.showSnackBar('링크를 열 수 없어요.');
      }
    } catch (_) {
      AppUtils.showSnackBar('링크를 열 수 없어요.');
    }
  }
}
