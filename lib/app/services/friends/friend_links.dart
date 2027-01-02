import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/services/friends/friend_api.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

/// The addresses that lead to me on the web, as a code on the screen or as a
/// link to send.
///
/// None is sent before its page on the website was seen once: a link that leads
/// nowhere is worse than none.
class FriendLinks {
  FriendLinks({
    required this._api,
    required this._box,
    required this._now,
    Future<bool?> Function(String url)? isThere,
  }) : _isThere = isThere ?? _answers;

  static const _pagesKey = 'webPages';

  final FriendApi _api;
  final LocalBox _box;
  final DateTime Function() _now;
  final Future<bool?> Function(String url) _isThere;

  /// The website knows what to do with those who come to be friends. Should it
  /// say otherwise, they are sent a message, which needs no page.
  final isOpen = true.obs;

  /// The code for others to scan, as long as it makes friends at once. Within
  /// Duit it can be scanned without a page.
  final code = Rxn<FriendLink>();

  /// Where my roster can be seen without the app. Null until it was asked for.
  final duty = Rxn<DutyLink>();

  /// Goes up with each account. What was asked for in the time of another is
  /// not for this one.
  int _accounts = 0;

  /// Forgets what belongs to the account.
  void forget() {
    _accounts++;
    _renewing = null;
    code.value = null;
    duty.value = null;
  }

  Set<String> get _pages => {
    ...?_box.read<List<dynamic>>(_pagesKey)?.whereType<String>(),
  };

  /// Whether there is a page at [url], and with that for all of its kind.
  Future<bool> leads(String url) async {
    final page = Uri.parse(url).pathSegments.firstOrNull;
    if (page == null) return false;
    final known = _pages;
    if (known.contains(page)) return true;
    final isThere = await _isThere(url);
    if (isThere == null) return false;
    if (page == 'f') isOpen.value = isThere;
    if (isThere) {
      unawaited(
        _box.write(_pagesKey, [...known, page]).catchError((Object _) {}),
      );
    }
    return isThere;
  }

  /// Null where nothing answers, which says nothing about the page.
  static Future<bool?> _answers(String url) async {
    try {
      final answer = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 8));
      return answer.statusCode == HttpStatus.ok;
    } catch (_) {
      return null;
    }
  }

  DateTime get _today => _now().toUtc().seoulWallTime;

  /// The server gives the same code back until five minutes before its end.
  static const _renewBefore = Duration(minutes: 5);

  Future<void>? _renewing;

  /// Sees to a code that still has some time.
  Future<void> renewCode() {
    if (_renewing case final renewing?) return renewing;
    late final Future<void> renewing;
    renewing = _renewCode().whenComplete(() {
      if (_renewing == renewing) _renewing = null;
    });
    return _renewing = renewing;
  }

  Future<void> _renewCode() async {
    final before = code.value;
    if (before != null &&
        before.instantUntil.difference(_today) > _renewBefore) {
      return;
    }
    final account = _accounts;
    final result = await _api.createLink(FriendLinkKind.qr);
    if (account != _accounts) return;
    if (result is RequestSuccess<FriendLink>) {
      code.value = result.data;
      unawaited(leads(result.data.url));
    } else if (before != null && !before.instantUntil.isAfter(_today)) {
      code.value = null;
    }
  }

  /// A link of [kind] that leads somewhere.
  Future<RequestResult<FriendLink>> create(FriendLinkKind kind) async {
    final result = await _api.createLink(kind);
    if (result is! RequestSuccess<FriendLink>) return result;
    if (await leads(result.data.url)) return result;
    unawaited(_api.closeLink(result.data.id));
    return RequestFail(null);
  }

  /// One to be put into the app itself, which needs no page.
  Future<RequestResult<FriendLink>> createForApp(FriendLinkKind kind) =>
      _api.createLink(kind);

  Future<void> close(FriendLink link) => _api.closeLink(link.id);

  // ---------- My roster without the app ----------

  Future<void> loadDuty() async {
    if (!isOpen.value) return;
    final account = _accounts;
    final before = duty.value;
    final result = await _api.getDutyLink();
    // It may have been changed here meanwhile.
    if (account != _accounts || !identical(duty.value, before)) return;
    if (result is RequestSuccess<DutyLink>) duty.value = result.data;
  }

  /// Opens my roster to whoever has the address, or changes what they see.
  Future<RequestResult<DutyLink>> openDuty({
    required bool hidesPast,
    required bool showsSleep,
  }) async {
    final account = _accounts;
    final result = await _api.openDutyLink(
      hidesPast: hidesPast,
      showsSleep: showsSleep,
    );
    if (result is! RequestSuccess<DutyLink>) return result;
    final url = result.data.url;
    if (url == null || !await leads(url)) {
      await closeDuty();
      return RequestFail(null);
    }
    if (account == _accounts) duty.value = result.data;
    return result;
  }

  /// Nobody sees anything under the old address from now on.
  Future<RequestResult<bool>> closeDuty() async {
    final account = _accounts;
    final before = duty.value;
    final result = await _api.closeDutyLink();
    if (result is RequestSuccess<bool> && account == _accounts) {
      duty.value = DutyLink(
        hidesPast: before?.hidesPast ?? true,
        showsSleep: before?.showsSleep ?? true,
      );
    }
    return result;
  }
}
