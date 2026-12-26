import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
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
import 'package:duty_it/app/services/event_type_catalog_service.dart';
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
  bool _eligibilityEdited = false;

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

  EventTypeCatalogService get _types =>
      EventTypeCatalogService.ensureRegistered();

  /// The event types to choose from: the server's list but volunteering,
  /// which has alerts of its own, then any type a saved condition has that
  /// those lack, such as volunteering saved before, so it can still be
  /// turned off. Read in an Obx, it follows the server's list.
  List<EventTypeInfo> get eventTypes {
    final offered = _types.catalog.feedTypes;
    final codes = {for (final type in offered) type.code};
    final saved = <String, EventTypeInfo>{};
    for (final subscriptions in _existingSubscriptions.values) {
      final draft = subscriptions.first.toDraft();
      final code = draft.eventTypeCode;
      if (draft.type == NotificationSubscriptionType.eventType &&
          code != null &&
          !codes.contains(code)) {
        saved[code] ??= EventTypeInfo(code: code, name: draft.label);
      }
    }
    return [...offered, ...saved.values];
  }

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
    } else {
      // A list over five minutes old is read again while the screen is open.
      _types.refreshIfStale();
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

  bool isEventTypeSelected(EventTypeInfo eventType) {
    return drafts.containsKey(_eventTypeDraft(eventType).key);
  }

  void toggleEventType(EventTypeInfo eventType) {
    _toggleDraft(_eventTypeDraft(eventType));
  }

  static NotificationSubscriptionDraft _eventTypeDraft(EventTypeInfo type) =>
      NotificationSubscriptionDraft(
        type: NotificationSubscriptionType.eventType,
        eventTypeCode: type.code,
        eventTypeName: type.name,
      );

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
    _eligibilityEdited = true;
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
    // A keyword still in the field is one of them. The button that turns the
    // alerts off leaves it alone.
    if (!willClearSubscriptions && keywordController.text.trim().isNotEmpty) {
      addKeyword();
      // It says why when the text cannot be a keyword.
      if (keywordController.text.isNotEmpty) return;
    }
    if (drafts.isEmpty && _existingSubscriptions.isEmpty) {
      AppUtils.showSnackBar('알림 받을 조건을 하나 이상 골라주세요.');
      return;
    }
    final page = Get.currentRoute;
    isSaving.value = true;
    var changed = false;

    // Every condition saved under the key goes, or alerts would keep coming
    // for a word no longer on the list.
    Future<bool> deleteSaved(
      String key, {
      NotificationSubscription? keep,
    }) async {
      final subscriptions = _existingSubscriptions[key];
      if (subscriptions == null) return true;
      for (final subscription in [...subscriptions]) {
        if (subscription == keep) continue;
        if (!_sameOwner) return false;
        final result = await api.deleteSubscription(subscription.id);
        if (!_sameOwner) return false;
        if (result is! RequestSuccess<bool> || !result.data) {
          AppUtils.showSnackBar(
            (result is RequestFail ? result.serverFail?.message : null) ??
                '맞춤 알림 조건을 삭제하지 못했어요.',
          );
          return false;
        }
        subscriptions.remove(subscription);
        changed = true;
      }
      if (subscriptions.isEmpty) _existingSubscriptions.remove(key);
      return true;
    }

    try {
      final desiredKeys = drafts.keys.toSet();

      final existingKeys = _existingSubscriptions.keys.toSet();

      // A failed addition must not cost any of the existing conditions.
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

      // The selector shows the most common eligibility. Leave mixed
      // subscriptions alone until the member explicitly changes it.
      if (isVolunteerMode && _eligibilityEdited) {
        for (final key in desiredKeys.intersection(existingKeys)) {
          if (!_sameOwner) return;
          final saved = _existingSubscriptions[key]!;
          bool matches(NotificationSubscription item) =>
              (item.eligibility ?? VolunteerEligibility.all) ==
              eligibility.value;
          if (saved.every(matches)) continue;
          // Keep one working copy while removing any legacy duplicates.
          final keep = saved.firstWhere(matches, orElse: () => saved.first);
          if (!await deleteSaved(key, keep: keep)) return;
          if (matches(keep)) continue;
          if (!_sameOwner) return;
          changed = true;
          if (!await _replaceEligibility(keep)) return;
          _createdConditions = true;
        }
      }

      for (final key in existingKeys.difference(desiredKeys)) {
        if (!await deleteSaved(key)) return;
      }

      if (!_sameOwner) return;
      PermissionStatus? permission;
      if (_createdConditions && drafts.isNotEmpty) {
        try {
          permission = await _requestPermission();
        } catch (_) {
          permission = PermissionStatus.denied;
        }
      }
      if (!_sameOwner) return;
      // Left meanwhile, it is closing already: the page below is not to go in
      // its place.
      if (Get.currentRoute == page) AppUtils.back();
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

  // The API has no update operation and rejects another subscription for
  // the same target. Finish one DELETE/POST pair before touching the next.
  // Even if the page closes, finish this pair only for the original account.
  Future<bool> _replaceEligibility(NotificationSubscription old) async {
    final client = api;
    final owner = _ownerUid;
    bool active() => !client.isClosed && owner == _currentUid();
    final original = old.toDraft();
    final desired = original.withEligibility(eligibility.value);
    final key = original.key;

    Future<bool> create(NotificationSubscriptionDraft draft) async {
      if (!active()) return false;
      try {
        final result = await client.createSubscription(draft);
        if (!active() || result is! RequestSuccess<NotificationSubscription>) {
          return false;
        }
        _existingSubscriptions[key] = [result.data];
        return true;
      } catch (_) {
        return false;
      }
    }

    var deleted = false;
    try {
      final result = await client.deleteSubscription(old.id);
      deleted = result is RequestSuccess<bool> && result.data;
      final status = result is RequestFail ? result.response?.statusCode : null;
      // A rejection can mean someone already removed this condition on
      // another device. Do not recreate it on the strength of a stale form.
      if (status != null && status >= 400 && status < 500) {
        if (_sameOwner) AppUtils.showSnackBar('알림 조건을 다시 불러온 뒤 저장해 주세요.');
        return false;
      }
    } catch (_) {
      // The server may have applied a request whose reply was lost.
    }
    if (!active()) return false;
    if (deleted) {
      _existingSubscriptions.remove(key);
      if (await create(desired)) return true;
    }

    // Check just this target without discarding other edits. Never remove
    // a subscription created meanwhile, including a successful retry.
    if (!active()) return false;
    try {
      final read = await client.getSubscriptions();
      if (!active()) return false;
      if (read is RequestSuccess<List<NotificationSubscription>>) {
        final found = read.data.where((s) => s.toDraft().key == key).toList();
        if (found.isEmpty) {
          _existingSubscriptions.remove(key);
        } else {
          _existingSubscriptions[key] = found;
          if (found.every(
            (s) =>
                (s.eligibility ?? VolunteerEligibility.all) ==
                desired.eligibility,
          )) {
            return true;
          }
        }
      }
    } catch (_) {
      // If deletion was confirmed, still try restoring the old condition.
    }
    if (!_existingSubscriptions.containsKey(key)) await create(original);
    if (_sameOwner) {
      AppUtils.showSnackBar(
        _existingSubscriptions.containsKey(key)
            ? '봉사 알림 대상을 변경하지 못했어요. 다시 시도해 주세요.'
            : '봉사 알림 조건을 복구하지 못했어요. 이 화면에서 다시 저장해 주세요.',
      );
    }
    return false;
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
    if (isVolunteerMode) {
      _eligibilityEdited = false;
      eligibility.value =
          filtered.volunteerEligibility ??
          VolunteerFilterService.chosenEligibility;
      _pickedOrganizations.assignAll([
        for (final draft in drafts.values)
          if (draft.volunteerOrganization case final organization?)
            VolunteerOrganization(id: organization.id, name: organization.name),
      ]);
    }
    return true;
  }

  Future<void> _fetchCompanies() async {
    final result = await api.getBookmarkedCompanies();
    if (result is RequestFail) {
      AppUtils.showSnackBar(
        result.serverFail?.message ?? '병원·시설 목록을 불러오지 못했어요.',
      );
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
