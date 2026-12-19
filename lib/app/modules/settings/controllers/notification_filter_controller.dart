import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/models/volunteer_organization.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/search_filter/widgets/host_selection_bottom_modal.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/modules/settings/models/subscription_keyword.dart';
import 'package:duty_it/app/modules/volunteer/controllers/volunteer_organization_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter_service.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

enum NotificationFilterMode {
  event,
  job,
  volunteer;

  String get title => switch (this) {
    event => '행사공고 맞춤 알림',
    job => '채용공고 맞춤 알림',
    volunteer => '봉사 맞춤 알림',
  };

  String get description => switch (this) {
    event => '선택한 조건 중 하나라도 맞는 새 행사를 알려드려요.',
    job => '선택한 조건 중 하나라도 맞는 새 채용공고를 알려드려요.',
    volunteer => '선택한 조건 중 하나라도 맞는 새 봉사를 알려드려요.',
  };

  String get keywordHint => switch (this) {
    event => '예: 보수교육, 컨퍼런스',
    job => '예: 간호사, 조무사',
    volunteer => '예: 의료봉사, 호스피스',
  };

  NotificationSubscriptionType get keywordType => switch (this) {
    event => NotificationSubscriptionType.eventKeyword,
    job => NotificationSubscriptionType.jobKeyword,
    volunteer => NotificationSubscriptionType.volunteerKeyword,
  };

  /// Whether conditions of [type] are set on this page.
  bool includes(NotificationSubscriptionType type) => switch (this) {
    event => type.isEvent,
    job => type.isJob,
    volunteer => type.isVolunteer,
  };
}

class NotificationFilterController extends GetxController {
  NotificationFilterController({
    Future<PermissionStatus> Function()? requestPermission,
    String? Function()? currentUid,
  }) : _requestPermission =
           requestPermission ?? (() => Permission.notification.request()),
       _currentUid =
           currentUid ?? (() => FirebaseAuth.instance.currentUser?.uid);

  final Future<PermissionStatus> Function() _requestPermission;
  final String? Function() _currentUid;
  String? _ownerUid;
  bool _hasLoaded = false;
  bool _createdConditions = false;

  final TextEditingController keywordController = TextEditingController();
  final TextEditingController targetSearchController = TextEditingController();

  final RxBool isLoading = false.obs;
  final RxBool isSaving = false.obs;
  final RxBool hasLoadError = false.obs;
  final RxMap<String, NotificationSubscriptionDraft> drafts =
      <String, NotificationSubscriptionDraft>{}.obs;
  final RxList<NotificationCompany> companies = <NotificationCompany>[].obs;
  final RxString targetQuery = ''.obs;

  /// Companies the server found for the typed name, beyond the bookmarked.
  final RxList<NotificationCompany> companyResults =
      <NotificationCompany>[].obs;
  final RxBool isSearchingCompanies = false.obs;

  /// Whether the last company search failed, so the empty list is not read
  /// as "no such company".
  final RxBool hasCompanySearchError = false.obs;
  int _companySearch = 0;

  /// Who the volunteer programs told of must be open to. The server keeps
  /// it on each volunteer condition; the page sets it for all of them.
  final Rx<VolunteerEligibility> eligibility = VolunteerEligibility.all.obs;

  /// The organizations with the most programs open, offered before a name
  /// is typed.
  final RxList<VolunteerOrganization> suggestedOrganizations =
      <VolunteerOrganization>[].obs;

  /// Organizations the server found for the typed name.
  final RxList<VolunteerOrganization> organizationResults =
      <VolunteerOrganization>[].obs;
  final RxBool isSearchingOrganizations = false.obs;
  final RxBool hasOrganizationSearchError = false.obs;
  int _organizationSearch = 0;

  /// Organizations chosen before the page opened or picked from a search.
  /// They stay listed when unchecked, to be checked again.
  final RxList<VolunteerOrganization> _pickedOrganizations =
      <VolunteerOrganization>[].obs;

  /// The saved conditions by key. One key can hold more than one: the
  /// server once kept the same words apart when their order or case
  /// differed, and the app counts those as one condition.
  final Map<String, List<NotificationSubscription>> _existingSubscriptions =
      <String, List<NotificationSubscription>>{};

  ApiClient get api => Get.find<ApiClient>();

  late final NotificationFilterMode mode;

  bool get isEventMode => mode == NotificationFilterMode.event;
  bool get isJobMode => mode == NotificationFilterMode.job;
  bool get isVolunteerMode => mode == NotificationFilterMode.volunteer;
  bool get canApply => !isLoading.value && !isSaving.value && _hasLoaded;
  bool get willClearSubscriptions =>
      _existingSubscriptions.isNotEmpty && drafts.isEmpty;

  bool get _sameOwner =>
      !isClosed && _ownerUid != null && _ownerUid == _currentUid();

  /// Event types to alert of. Volunteering has alerts of its own; one
  /// saved before stays offered so it can be turned off.
  List<EventType> get eventTypes => [
    for (final type in EventType.values)
      if (type != EventType.VOLUNTEER || _savedVolunteerEventType) type,
  ];
  bool _savedVolunteerEventType = false;

  List<WorkRegion> get regions => supportedJobFilterWorkRegions;

  /// Regions chosen down to a district, which the region chips cannot show.
  List<NotificationSubscriptionDraft> get districtDrafts => [
    for (final draft in drafts.values)
      if (draft.type == NotificationSubscriptionType.volunteerRegion &&
          draft.sigungu != null)
        draft,
  ];

  /// The organizations chosen before or picked from a search, those with
  /// the typed name once one is typed.
  List<VolunteerOrganization> get pickedOrganizations {
    final query = SubscriptionKeyword.normalize(targetQuery.value);
    return [
      for (final organization in _pickedOrganizations)
        if (query.isEmpty ||
            SubscriptionKeyword.normalize(organization.name).contains(query))
          organization,
    ];
  }

  /// Below the picked: the suggestions, or once a name is typed, what the
  /// server found for it.
  List<VolunteerOrganization> get offeredOrganizations {
    final query = SubscriptionKeyword.normalize(targetQuery.value);
    final seen = {
      for (final organization in pickedOrganizations) organization.id,
    };
    final offered = query.isEmpty
        ? suggestedOrganizations
        : organizationResults;
    return [
      for (final organization in offered)
        if (seen.add(organization.id)) organization,
    ];
  }

  /// The bookmarked companies and the ones already chosen, or, once a name
  /// is typed, those of them with the name and then the server's results.
  List<NotificationCompany> get filteredCompanies {
    final query = SubscriptionKeyword.normalize(targetQuery.value);
    final chosen = [
      for (final draft in drafts.values)
        if (draft.type == NotificationSubscriptionType.jobCompany)
          ?draft.company,
    ];
    final seen = <int>{};
    final local = [
      for (final company in [...companies, ...chosen])
        if (seen.add(company.id) &&
            (query.isEmpty ||
                SubscriptionKeyword.normalize(company.name).contains(query)))
          company,
    ];
    if (query.isEmpty) return local;
    return [
      ...local,
      for (final company in companyResults)
        if (seen.add(company.id)) company,
    ];
  }

  @override
  void onInit() {
    super.onInit();

    mode = Get.arguments is NotificationFilterMode
        ? Get.arguments as NotificationFilterMode
        : NotificationFilterMode.event;

    targetSearchController.addListener(() {
      targetQuery.value = targetSearchController.text;
    });
    if (isJobMode) {
      debounce(
        targetQuery,
        (_) => _searchCompanies(),
        time: const Duration(milliseconds: 300),
      );
    } else if (isVolunteerMode) {
      debounce(
        targetQuery,
        (_) => _searchOrganizations(),
        time: const Duration(milliseconds: 300),
      );
    }
  }

  /// Searches again for what is typed, after a failed search.
  Future<void> retryCompanySearch() => _searchCompanies();

  Future<void> _searchCompanies() async {
    final query = targetQuery.value.trim();
    final search = ++_companySearch;
    hasCompanySearchError.value = false;
    if (query.isEmpty) {
      companyResults.clear();
      isSearchingCompanies.value = false;
      return;
    }
    isSearchingCompanies.value = true;
    try {
      final result = await api.searchCompanies(keyword: query, size: 20);
      if (isClosed || search != _companySearch) return;
      if (result is! RequestSuccess<CompanyPage>) {
        companyResults.clear();
        hasCompanySearchError.value = true;
        return;
      }
      companyResults.assignAll([
        for (final company in result.data.companies)
          NotificationCompany.of(company),
      ]);
    } catch (_) {
      if (!isClosed && search == _companySearch) {
        companyResults.clear();
        hasCompanySearchError.value = true;
      }
    } finally {
      if (!isClosed && search == _companySearch) {
        isSearchingCompanies.value = false;
      }
    }
  }

  /// Searches again for what is typed, after a failed search.
  Future<void> retryOrganizationSearch() => _searchOrganizations();

  Future<void> _searchOrganizations() async {
    final query = targetQuery.value.trim();
    final search = ++_organizationSearch;
    hasOrganizationSearchError.value = false;
    if (query.isEmpty) {
      organizationResults.clear();
      isSearchingOrganizations.value = false;
      return;
    }
    isSearchingOrganizations.value = true;
    try {
      final result = await api.searchVolunteerOrganizations(
        keyword: query,
        size: 20,
      );
      if (isClosed || search != _organizationSearch) return;
      if (result is! RequestSuccess<List<VolunteerOrganization>>) {
        organizationResults.clear();
        hasOrganizationSearchError.value = true;
        return;
      }
      organizationResults.assignAll(result.data);
    } catch (_) {
      if (!isClosed && search == _organizationSearch) {
        organizationResults.clear();
        hasOrganizationSearchError.value = true;
      }
    } finally {
      if (!isClosed && search == _organizationSearch) {
        isSearchingOrganizations.value = false;
      }
    }
  }

  /// A few organizations to pick from before a name is typed. Without
  /// them the search is still there, so a failure says nothing.
  Future<void> _suggestOrganizations() async {
    try {
      final result = await api.searchVolunteerOrganizations(size: 8);
      if (isClosed || result is! RequestSuccess<List<VolunteerOrganization>>) {
        return;
      }
      suggestedOrganizations.assignAll(result.data);
    } catch (_) {}
  }

  @override
  void onReady() {
    super.onReady();
    load();
  }

  @override
  void onClose() {
    keywordController.dispose();
    targetSearchController.dispose();
    super.onClose();
  }

  Future<void> load() async {
    if (isClosed || isLoading.value || isSaving.value) return;
    _ownerUid = _currentUid();
    _hasLoaded = false;
    hasLoadError.value = false;
    isLoading.value = true;
    if (_ownerUid == null) {
      // This route can also be opened directly, outside the signed-in prompt.
      // Replace it so cancelling login returns to the original screen.
      Get.offNamed(Routes.LOGIN, arguments: mode);
      return;
    }
    try {
      _hasLoaded = _sameOwner && await _fetchSubscriptions();
      if (!_hasLoaded) {
        hasLoadError.value = true;
      } else if (isJobMode) {
        await _fetchCompanies();
      } else if (isVolunteerMode) {
        await _suggestOrganizations();
      }
    } catch (_) {
      if (!isClosed) hasLoadError.value = true;
    } finally {
      if (!isClosed) isLoading.value = false;
    }
  }

  void addKeyword() {
    if (isSaving.value) return;
    final keyword = SubscriptionKeyword.clean(keywordController.text);
    if (keyword.isEmpty) return;
    if (keyword.length > SubscriptionKeyword.maxLength) {
      AppUtils.showSnackBar('키워드는 50자 이내로 입력해 주세요.');
      return;
    }
    if (SubscriptionKeyword.words(keyword).isEmpty) {
      AppUtils.showSnackBar('키워드에 글자나 숫자를 넣어 주세요.');
      return;
    }

    final draft = NotificationSubscriptionDraft(
      type: mode.keywordType,
      keyword: keyword,
    );

    drafts[draft.key] = draft;
    keywordController.clear();
    HapticFeedback.lightImpact();
  }

  void removeDraft(String key) {
    if (isSaving.value) return;
    drafts.remove(key);
    HapticFeedback.lightImpact();
  }

  bool isEventTypeSelected(EventType eventType) {
    return drafts.containsKey(
      NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventType,
        eventType: eventType,
      ).key,
    );
  }

  void toggleEventType(EventType eventType) {
    final draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.eventType,
      eventType: eventType,
    );
    _toggleDraft(draft);
  }

  bool isHostSelected(Host host) {
    return drafts.containsKey(
      NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventHost,
        host: host,
      ).key,
    );
  }

  void toggleHost(Host host) {
    final draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.eventHost,
      host: host,
    );
    _toggleDraft(draft);
  }

  void showHostSelectionBottomModal() {
    showDuitBottomSheet(
      context: Get.context!,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => HostSelectionBottomModal(
        onHostSelected: toggleHost,
        isSelected: isHostSelected,
        sortDirection: SortDirection.ASC,
        field: 'NAME',
      ),
    );
  }

  bool isCompanySelected(NotificationCompany company) {
    return drafts.containsKey(
      NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.jobCompany,
        company: company,
      ).key,
    );
  }

  void toggleCompany(NotificationCompany company) {
    final draft = NotificationSubscriptionDraft(
      type: NotificationSubscriptionType.jobCompany,
      company: company,
    );
    _toggleDraft(draft);
  }

  void selectEligibility(VolunteerEligibility value) {
    if (isSaving.value || eligibility.value == value) return;
    eligibility.value = value;
    HapticFeedback.selectionClick();
  }

  NotificationSubscriptionDraft _regionDraft(WorkRegion region) =>
      NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.volunteerRegion,
        region: region,
      );

  bool isRegionSelected(WorkRegion region) =>
      drafts.containsKey(_regionDraft(region).key);

  void toggleRegion(WorkRegion region) => _toggleDraft(_regionDraft(region));

  NotificationSubscriptionDraft _organizationDraft(
    VolunteerOrganization organization,
  ) => NotificationSubscriptionDraft(
    type: NotificationSubscriptionType.volunteerOrganization,
    volunteerOrganization: VolunteerOrganizationRef(
      id: organization.id,
      name: organization.name,
    ),
  );

  bool isOrganizationSelected(VolunteerOrganization organization) =>
      drafts.containsKey(_organizationDraft(organization).key);

  void toggleOrganization(VolunteerOrganization organization) {
    if (isSaving.value) return;
    final id = organization.id;
    if (!suggestedOrganizations.any((offered) => offered.id == id) &&
        !_pickedOrganizations.any((picked) => picked.id == id)) {
      _pickedOrganizations.add(organization);
    }
    _toggleDraft(_organizationDraft(organization));
  }

  void resetDrafts() {
    if (isSaving.value) return;
    drafts.clear();
    keywordController.clear();
    targetSearchController.clear();
  }

  Future<void> apply() async {
    if (isSaving.value) return;
    if (!_hasLoaded || !_sameOwner) {
      AppUtils.showSnackBar('알림 조건을 다시 불러온 뒤 저장해 주세요.');
      return;
    }
    if (drafts.isEmpty && _existingSubscriptions.isEmpty) {
      AppUtils.showSnackBar('알림 받을 조건을 하나 이상 골라주세요.');
      return;
    }
    isSaving.value = true;
    var changed = false;

    // Every condition saved under the key goes, or alerts would keep coming
    // for a word no longer on the list.
    Future<bool> deleteSaved(String key) async {
      final subscriptions = _existingSubscriptions[key];
      if (subscriptions == null) return true;
      for (final subscription in [...subscriptions]) {
        if (!_sameOwner) return false;
        final result = await api.deleteSubscription(subscription.id);
        if (!_sameOwner) return false;
        if (result is RequestFail) {
          AppUtils.showSnackBar(
            result.serverFail?.message ?? '맞춤 알림 조건을 삭제하지 못했어요.',
          );
          return false;
        }
        subscriptions.remove(subscription);
        changed = true;
      }
      _existingSubscriptions.remove(key);
      return true;
    }

    try {
      final desiredKeys = drafts.keys.toSet();

      // The server cannot change who a condition's programs are open to,
      // and keeps one condition per keyword, region or organization: one
      // saved for other people goes before it is saved again.
      if (isVolunteerMode) {
        final stale = [
          for (final MapEntry(:key, value: saved)
              in _existingSubscriptions.entries)
            if (desiredKeys.contains(key) &&
                saved.any(
                  (subscription) =>
                      subscription.eligibility != eligibility.value,
                ))
              key,
        ];
        for (final key in stale) {
          if (!await deleteSaved(key)) return;
        }
      }

      final existingKeys = _existingSubscriptions.keys.toSet();

      for (final key in desiredKeys.difference(existingKeys)) {
        if (!_sameOwner) return;
        final draft = drafts[key];
        if (draft == null) continue;

        final result = await api.createSubscription(
          isVolunteerMode ? draft.withEligibility(eligibility.value) : draft,
        );
        if (!_sameOwner) return;
        if (result is RequestFail) {
          AppUtils.showSnackBar(
            result.serverFail?.message ?? '맞춤 알림 조건을 저장하지 못했어요.',
          );
          return;
        }
        _existingSubscriptions[key] = [
          (result as RequestSuccess<NotificationSubscription>).data,
        ];
        _createdConditions = true;
        changed = true;
      }

      for (final key in existingKeys.difference(desiredKeys)) {
        if (!await deleteSaved(key)) return;
      }

      PermissionStatus? permission;
      if (_createdConditions && drafts.isNotEmpty) {
        try {
          permission = await _requestPermission();
        } catch (_) {
          permission = PermissionStatus.denied;
        }
      }
      if (!_sameOwner) return;
      Get.back(result: true);
      if (permission != null &&
          !permission.isGranted &&
          !permission.isProvisional) {
        AppUtils.showSnackBar('조건은 저장했어요. 푸시 알림을 받으려면 기기 알림 설정을 확인해 주세요.');
      }
    } catch (_) {
      if (_sameOwner) {
        AppUtils.showSnackBar('알림 조건을 저장하지 못했어요. 다시 시도해 주세요.');
      }
    } finally {
      if (!isClosed) isSaving.value = false;
      // A company's or an organization's page shows whether its alert is on.
      if (changed && isJobMode) CompanyService.alertsChanged();
      if (changed && isVolunteerMode) {
        VolunteerOrganizationController.alertsChanged();
      }
    }
  }

  Future<bool> _fetchSubscriptions() async {
    final result = await api.getSubscriptions();
    if (!_sameOwner) return false;
    if (result is RequestFail) {
      AppUtils.showSnackBar(
        result.serverFail?.message ?? '맞춤 알림 조건을 불러오지 못했어요.',
      );
      return false;
    }

    final all = (result as RequestSuccess<List<NotificationSubscription>>).data;
    final filtered = all
        .where((subscription) => mode.includes(subscription.type))
        .toList();

    _existingSubscriptions.clear();
    for (final subscription in filtered) {
      _existingSubscriptions
          .putIfAbsent(subscription.toDraft().key, () => [])
          .add(subscription);
    }

    drafts.assignAll({
      for (final MapEntry(:key, value: saved) in _existingSubscriptions.entries)
        key: saved.first.toDraft(),
    });
    _savedVolunteerEventType = filtered.any(
      (subscription) =>
          subscription.type == NotificationSubscriptionType.eventType &&
          subscription.eventType == EventType.VOLUNTEER,
    );
    if (isVolunteerMode) {
      eligibility.value = _savedEligibility(filtered) ?? _feedEligibility();
      _pickedOrganizations.assignAll([
        for (final draft in drafts.values)
          if (draft.volunteerOrganization case final organization?)
            VolunteerOrganization(id: organization.id, name: organization.name),
      ]);
    }
    return true;
  }

  /// Who most saved volunteer conditions are for, the newest winning a tie
  /// as the server lists the newest first.
  static VolunteerEligibility? _savedEligibility(
    List<NotificationSubscription> saved,
  ) {
    final counts = <VolunteerEligibility, int>{};
    for (final subscription in saved) {
      if (subscription.eligibility case final eligibility?) {
        counts[eligibility] = (counts[eligibility] ?? 0) + 1;
      }
    }
    VolunteerEligibility? most;
    for (final subscription in saved) {
      final eligibility = subscription.eligibility;
      if (eligibility == null) continue;
      if (most == null || counts[eligibility]! > counts[most]!) {
        most = eligibility;
      }
    }
    return most;
  }

  /// Before any volunteer condition, who the person filters the feed for.
  static VolunteerEligibility _feedEligibility() =>
      Get.isRegistered<VolunteerFilterService>()
      ? Get.find<VolunteerFilterService>().filter.eligibility
      : VolunteerEligibility.all;

  Future<void> _fetchCompanies() async {
    final result = await api.getBookmarkedCompanies();
    if (result is RequestFail) {
      AppUtils.showSnackBar(result.serverFail?.message ?? '회사 목록을 불러오지 못했어요.');
      return;
    }

    companies.assignAll([
      for (final company in (result as RequestSuccess<List<Company>>).data)
        NotificationCompany.of(company),
    ]);
  }

  void _toggleDraft(NotificationSubscriptionDraft draft) {
    if (isSaving.value) return;
    if (drafts.containsKey(draft.key)) {
      drafts.remove(draft.key);
    } else {
      drafts[draft.key] = draft;
    }

    HapticFeedback.lightImpact();
  }
}
