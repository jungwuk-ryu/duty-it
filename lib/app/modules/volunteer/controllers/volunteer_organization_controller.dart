import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/volunteer_bookmarks.dart';
import 'package:get/get.dart';

/// An organization's page: who it is and the programs it posted.
class VolunteerOrganizationController extends GetxController {
  VolunteerOrganizationController(VolunteerOrganizationRef organization)
    : organization = VolunteerOrganization(
        id: organization.id,
        name: organization.name,
      ).obs;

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

  /// The person's alert for this organization's new programs.
  final RxnInt subscriptionId = RxnInt();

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
    try {
      final result = await Get.find<ApiClient>().getVolunteerOrganization(
        organization.value.id,
      );
      if (isClosed) return;
      if (result is RequestSuccess<VolunteerOrganizationDetail>) {
        final detail = result.data;
        organization.value = detail.organization;
        subscriptionId.value = detail.subscriptionId;
        programs.assignAll([
          for (final program in detail.programs) program.obs,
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

  Future<void> toggleBookmark(Rx<VolunteerProgram> programRx) =>
      VolunteerBookmarks.toggle(programRx);

  void openProgram(Rx<VolunteerProgram> programRx) => Get.toNamed(
    Routes.VOLUNTEER_DETAIL,
    arguments: {'programRx': programRx},
    preventDuplicates: false,
  );
}
