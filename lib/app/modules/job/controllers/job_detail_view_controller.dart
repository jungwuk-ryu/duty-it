import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:duty_it/app/modules/company/views/company_detail_view.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

class JobDetailViewController extends GetxController {
  final RxBool isLoading = false.obs;

  /// Whether the whole posting could not be loaded, and the page shows only
  /// what it was opened with.
  final RxBool loadFailed = false.obs;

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
      Get.back();
      return;
    }
    CompanyDetailView.open(company);
  }

  @override
  void onInit() {
    super.onInit();

    final arguments = Get.arguments;
    if (arguments is! Map || arguments['jobRx'] is! Rx<JobPosting>) {
      AppUtils.showSnackBar('채용 정보를 불러오지 못했습니다.');
      Get.back();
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
        jobRx.value = bookmarkTouched
            ? detail.copyWith(isBookmarked: job.isBookmarked)
            : detail;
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
    }
  }

  /// Calls whoever takes questions about the posting.
  Future<void> call(String phone) => PhoneCall.to(phone);

  Future<void> copyAddress() async {
    await Clipboard.setData(ClipboardData(text: job.mapSearchAddress));
    AppUtils.showSnackBar('주소를 복사했어요.');
  }

  Future<void> openWorkLocationMap() async {
    final address = job.mapSearchAddress;
    if (address.isEmpty) {
      AppUtils.showSnackBar('근무 예정지 주소가 없습니다.');
      return;
    }

    if (await _launchMapUri(
      _defaultMapUri(address),
      mode: LaunchMode.externalApplication,
    )) {
      return;
    }

    final didOpenFallback = await _launchMapUri(
      _naverMapSearchUri(address),
      mode: LaunchMode.inAppBrowserView,
    );
    if (!didOpenFallback) {
      AppUtils.showSnackBar('지도에서 주소를 열지 못했습니다.');
    }
  }

  Future<bool> _launchMapUri(Uri uri, {required LaunchMode mode}) async {
    try {
      return await launchUrl(uri, mode: mode);
    } catch (_) {
      return false;
    }
  }

  Uri _defaultMapUri(String address) {
    if (kIsWeb) return _naverMapSearchUri(address);

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return Uri(
          scheme: 'geo',
          path: '0,0',
          query: 'q=${Uri.encodeComponent(address)}',
        );
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return Uri.https('maps.apple.com', '/', {'q': address});
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.windows:
        return _naverMapSearchUri(address);
    }
  }

  Uri _naverMapSearchUri(String address) {
    return Uri.https('map.naver.com', '/p/search/$address');
  }
}
