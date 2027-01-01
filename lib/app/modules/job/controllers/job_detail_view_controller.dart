import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/map_search.dart';
import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

class JobDetailViewController extends GetxController {
  final RxBool isLoading = false.obs;

  /// Whether the whole posting could not be loaded, and the page shows only
  /// what it was opened with.
  final RxBool loadFailed = false.obs;

  /// Whether the posting has been taken down since the page's copy of it.
  final RxBool isGone = false.obs;

  /// Whether to ask if they applied: they were at the posting itself, which
  /// tells nothing of what they did there.
  final RxBool asksIfApplied = false.obs;

  late final Rx<JobPosting> jobRx;
  bool _hasJob = false;

  /// Whether the page got a posting to show. Without one it closes.
  bool get hasJob => _hasJob;
  JobPosting get job => jobRx.value;

  /// The company whose page opened this posting, if one did.
  int? companyContext;

  /// The company behind the posting, as far as the posting tells.
  Company? get company {
    final id = job.companyId;
    if (id == null) return null;
    return Company(
      id: id,
      name: job.companyName,
      address: job.companyAddress,
      isBookmarked: job.isCompanyBookmarked,
    );
  }

  /// Opens the company's page, or goes back to it if it opened this one.
  void openCompany() {
    final company = this.company;
    if (company == null) return;
    if (companyContext == company.id) {
      AppUtils.back();
      return;
    }
    CompanyDetailView.open(company);
  }

  @override
  void onInit() {
    super.onInit();

    final arguments = Get.arguments;
    if (arguments is! Map || arguments['jobRx'] is! Rx<JobPosting>) {
      // The page is only being built; it closes once it is up.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppUtils.showSnackBar('채용 정보를 불러오지 못했습니다.');
        AppUtils.back();
      });
      return;
    }

    jobRx = arguments['jobRx'] as Rx<JobPosting>;
    _hasJob = true;
    final context = arguments['companyContext'];
    companyContext = context is int ? context : null;

    FirebaseAnalytics.instance.logSelectContent(
      contentType: 'job',
      itemId: job.id.toString(),
    );

    // A push loads the whole posting before opening it.
    if (arguments['loaded'] != true) loadJobDetail();
  }

  Future<void> loadJobDetail() async {
    isLoading.value = true;
    loadFailed.value = false;
    isGone.value = false;
    // A bookmark toggled while the detail loads is newer than the response.
    var bookmarked = job.isBookmarked;
    var bookmarkTouched = false;
    final bookmarkChanges = jobRx.listen((value) {
      if (value.isBookmarked != bookmarked) bookmarkTouched = true;
      bookmarked = value.isBookmarked;
    });
    try {
      final result = await Get.find<ApiClient>().getJobPostingDetail(job.id);
      if (result is RequestSuccess<JobPosting>) {
        // Only the nearby list knows how far away it is.
        final detail = result.data.copyWith(
          distanceKm: result.data.distanceKm ?? job.distanceKm,
        );
        if (!bookmarkTouched) jobRx.needsBookmarkRefresh = result.guestFallback;
        jobRx.value = bookmarkTouched || result.guestFallback
            ? detail.copyWith(isBookmarked: job.isBookmarked)
            : detail;
        CandidacyBook.current?.learn(job);
      } else if (result is RequestFail && result.response?.statusCode == 404) {
        isGone.value = true;
      } else {
        loadFailed.value = true;
      }
    } finally {
      await bookmarkChanges.cancel();
      isLoading.value = false;
    }
  }

  Future<void> openPostingUrl() async {
    final uri = job.externalPostingUri;
    if (uri == null) {
      AppUtils.showSnackBar(
        job.postingUrl.isEmpty ? '채용정보 링크가 없습니다.' : '채용정보 링크가 올바르지 않습니다.',
      );
      return;
    }

    final bool didLaunch;
    try {
      didLaunch = await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    } catch (_) {
      AppUtils.showSnackBar('채용정보 링크를 열지 못했습니다.');
      return;
    }

    if (!didLaunch) {
      AppUtils.showSnackBar('채용정보 링크를 열지 못했습니다.');
      return;
    }
    if (isClosed) return;
    final book = CandidacyBook.current;
    asksIfApplied.value =
        book != null &&
        !job.isClosed &&
        book.candidacies.value[job.id]?.hasApplied != true;
  }

  void answerIfApplied(bool hasApplied) {
    asksIfApplied.value = false;
    if (hasApplied) {
      unawaited(CandidacyActions.add(job, hasApplied: true));
    }
  }

  /// Calls whoever takes questions about the posting.
  Future<void> call(String phone) => PhoneCall.to(phone);

  Future<void> copyAddress() async {
    await Clipboard.setData(ClipboardData(text: job.mapSearchAddress));
    AppUtils.showSnackBar('주소를 복사했어요.');
  }

  Future<void> openWorkLocationMap() => MapSearch.open(job.mapSearchAddress);
}
