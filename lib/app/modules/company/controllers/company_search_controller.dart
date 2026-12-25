import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';

typedef SearchCompanies = Future<RequestResult<CompanyPage>> Function({
  String? keyword,
  int page,
  int size,
});

/// Finds companies by name. With no name typed it lists the companies
/// hiring most right now, so the page is never empty.
class CompanySearchController extends GetxController {
  CompanySearchController({
    this.search,
    this.debounceTime = const Duration(milliseconds: 300),
  });

  /// The server's company search; tests pass their own.
  final SearchCompanies? search;
  final Duration debounceTime;

  static const pageSize = 20;

  final searchController = TextEditingController();
  final RxString query = ''.obs;

  /// How many companies the current search found, once it is known.
  final RxnInt total = RxnInt();

  final Rx<PagingState<int, Company>> _state = PagingState<int, Company>().obs;
  PagingState<int, Company> get state => _state.value;

  int _generation = 0;
  Worker? _debounce;

  bool get isBrowsing => query.value.isEmpty;

  @override
  void onInit() {
    super.onInit();
    searchController.addListener(() {
      final next = searchController.text.trim();
      if (next != query.value) query.value = next;
    });
    _debounce = debounce(query, (_) {
      unawaited(_restart());
      if (query.value.isNotEmpty) {
        unawaited(
          FirebaseAnalytics.instance
              .logSearch(searchTerm: query.value, origin: 'company')
              .catchError((_) {}),
        );
      }
    }, time: debounceTime);
    // So each company shows whether its alert is on.
    unawaited(CompanyService.ensureRegistered().loadAlerts());
    unawaited(fetchNextPage());
  }

  @override
  void onClose() {
    _debounce?.dispose();
    searchController.dispose();
    super.onClose();
  }

  Future<void> fetchNextPage() async {
    final current = state;
    if (current.isLoading || !current.hasNextPage || current.error != null) {
      return;
    }
    await _fetch(_generation);
  }

  Future<void> retry() async {
    if (state.error == null) return;
    _state.value = state.copyWith(error: null);
    await _fetch(_generation);
  }

  Future<void> refreshResults() => _restart();

  /// After a sign-in from this page: a guest's answer knows none of the
  /// account's bookmarks or alerts.
  Future<void> reloadForAccount() {
    unawaited(CompanyService.ensureRegistered().loadAlerts());
    return _restart();
  }

  Future<void> _restart() async {
    final generation = ++_generation;
    total.value = null;
    _state.value = PagingState<int, Company>();
    await _fetch(generation);
  }

  Future<void> _fetch(int generation) async {
    final page = (state.keys?.lastOrNull ?? -1) + 1;
    _state.value = state.copyWith(isLoading: true, error: null);
    final keyword = query.value;
    final mark = CompanyService.ensureRegistered().mark;
    RequestResult<CompanyPage> result;
    try {
      result = await (search ?? Get.find<ApiClient>().searchCompanies)(
        keyword: keyword.isEmpty ? null : keyword,
        page: page,
        size: pageSize,
      );
    } catch (error) {
      result = RequestFail(null);
    }
    if (isClosed || generation != _generation) return;
    if (result is! RequestSuccess<CompanyPage>) {
      _state.value = state.copyWith(isLoading: false, error: result);
      return;
    }
    final found = result.data;
    CompanyService.ensureRegistered().remember(found.companies, since: mark);
    total.value = found.total;
    // A company can move to another page between requests.
    final shown = {for (final company in state.items ?? const []) company.id};
    _state.value = state.copyWith(
      isLoading: false,
      pages: [
        ...?state.pages,
        [
          for (final company in found.companies)
            if (shown.add(company.id)) company,
        ],
      ],
      keys: [...?state.keys, page],
      hasNextPage: found.hasNext,
    );
  }
}
