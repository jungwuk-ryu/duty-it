import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_chat_controller.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/settings/controllers/notification_settings_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/bookmark_sync.dart';
import 'package:duty_it/app/services/company_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/duty/duty_sync_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Where the assistant was opened from: a screen, and the item on it.
class AssistantVisit {
  const AssistantVisit({required this.screen, this.ref, this.label});

  /// One of the server's screens, such as `JOB_DETAIL`.
  final String screen;

  /// The item on it, such as `job:12`.
  final String? ref;

  /// What the item is called, for the chip that says where the chat opened.
  final String? label;

  AssistantVisit withoutItem() => AssistantVisit(screen: screen);

  @override
  bool operator ==(Object other) =>
      other is AssistantVisit && other.screen == screen && other.ref == ref;

  @override
  int get hashCode => Object.hash(screen, ref);
}

/// The AI assistant across the app: whether its way in shows, its state for
/// the signed-in account, and that account's conversation.
///
/// The server keeps the assistant off until it is switched on, and a guest
/// cannot ask the server about it, so the way in shows for a guest only
/// where an account found it here before.
class AssistantService extends GetxService with WidgetsBindingObserver {
  AssistantService({
    required this.currentUid,
    required this.authChanges,
    required this.backend,
    this._storage,
    void Function(AssistantEffect effect)? applyEffect,
    Future<void> Function()? openLogin,
    Future<void> Function(AssistantVisit? visit)? openChat,
  }) : _applyEffect = applyEffect ?? AssistantAppSync.apply,
       _openLogin = openLogin ?? (() async => Get.toNamed(Routes.LOGIN)),
       _openChat = openChat ?? _openChatRoute;

  factory AssistantService.firebase(ApiClient api) {
    final auth = FirebaseAuth.instance;
    Future<LocalBox>? box;
    return AssistantService(
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
      backend: ApiAssistantBackend.of(api),
      storage: () =>
          box ??= LocalBox.init(storageBoxName)
              .then((_) => LocalBox(storageBoxName)),
    );
  }

  static const storageBoxName = 'assistant';
  static const _availableKey = 'available';
  static const _introducedKey = 'introduced';
  static const _memoriesSeenKey = 'memoriesSeenAt';

  static AssistantService? get current => Get.isRegistered<AssistantService>()
      ? Get.find<AssistantService>()
      : null;

  static AssistantService ensureRegistered() =>
      current ??
      Get.put(
        AssistantService.firebase(Get.find<ApiClient>()),
        permanent: true,
      );

  final String? Function() currentUid;
  final Stream<String?> authChanges;
  final AssistantBackend backend;
  final Future<LocalBox> Function()? _storage;
  final void Function(AssistantEffect effect) _applyEffect;
  final Future<void> Function() _openLogin;
  final Future<void> Function(AssistantVisit? visit) _openChat;

  /// The way in shows: the server last said the assistant is here, even if
  /// it is closed for a while.
  final available = false.obs;

  /// The way in has been introduced on this device.
  final introduced = true.obs;

  /// The signed-in account the conversation belongs to, if any.
  final account = RxnString();

  /// The assistant's state for the signed-in account, once read.
  final status = Rxn<AssistantStatus>();

  /// Where the chat that is open was opened from.
  final visit = Rxn<AssistantVisit>();

  /// Bookmarks changed since the answers that show them were made, by item
  /// such as `job:12`, so that a card in an older answer shows the bookmark
  /// as it is now.
  final bookmarks = <String, bool>{}.obs;

  /// Notes a bookmark the server confirmed, for the chat's cards.
  static void noteBookmark(String ref, bool isBookmarked) {
    final service = current;
    if (service == null || service.isClosed) return;
    if (service.bookmarks[ref] != isBookmarked) {
      service.bookmarks[ref] = isBookmarked;
    }
  }

  StreamSubscription<String?>? _authSubscription;
  String? _uid;
  AssistantChatController? _chat;
  DateTime? _statusAt;

  /// Goes up whenever the leave to read the roster changes here.
  int _accessChanges = 0;
  AssistantVisit? _statusVisit;
  Future<AssistantStatus?>? _statusRequest;
  AssistantVisit? _statusRequestVisit;
  Timer? _resetTimer;
  bool _opening = false;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadFlags());
    _authSubscription = authChanges.distinct().listen(_changeAccount);
    _changeAccount(currentUid());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_authSubscription?.cancel());
    _resetTimer?.cancel();
    _closeChat();
    super.onClose();
  }

  Future<void> _loadFlags() async {
    try {
      final box = await _storage?.call();
      if (box == null || isClosed) return;
      // A check that already answered is newer than what was kept.
      if (_statusAt == null) {
        available.value = box.read<bool>(_availableKey) ?? false;
      }
      introduced.value = box.read<bool>(_introducedKey) ?? false;
    } catch (_) {
      // The way in shows once the server says so.
    }
  }

  Future<void> _write(String key, Object value) async {
    try {
      final box = await _storage?.call();
      await box?.write(key, value);
    } catch (_) {
      // Kept for the next launch only.
    }
  }

  void _setAvailable(bool value) {
    if (available.value != value) available.value = value;
    unawaited(_write(_availableKey, value));
  }

  /// The way in was introduced, or the user found it on their own.
  void markIntroduced() {
    if (introduced.value) return;
    introduced.value = true;
    unawaited(_write(_introducedKey, true));
  }

  /// When the signed-in account last looked at what the assistant
  /// remembers, on this device.
  Future<DateTime?> memoriesSeenAt() async {
    final uid = currentUid();
    if (uid == null) return null;
    try {
      final box = await _storage?.call();
      final seen = box?.read<String>('$_memoriesSeenKey:$uid');
      return seen == null ? null : DateTime.tryParse(seen);
    } catch (_) {
      return null;
    }
  }

  /// The signed-in account looked at what the assistant remembers.
  void markMemoriesSeen() {
    final uid = currentUid();
    if (uid == null) return;
    unawaited(
      _write('$_memoriesSeenKey:$uid', DateTime.now().toIso8601String()),
    );
  }

  void _changeAccount(String? uid) {
    if (isClosed || uid != currentUid() || uid == _uid) return;
    _uid = uid;
    _closeChat();
    account.value = uid;
    bookmarks.clear();
    status.value = null;
    _statusAt = null;
    _statusVisit = null;
    _statusRequest = null;
    _resetTimer?.cancel();
    if (uid != null) unawaited(refreshStatus(force: true));
  }

  void _closeChat() {
    final chat = _chat;
    _chat = null;
    if (chat == null) return;
    final tag = _chatTag(chat);
    if (tag != null && Get.isRegistered<AssistantChatController>(tag: tag)) {
      Get.delete<AssistantChatController>(tag: tag, force: true);
    } else if (!chat.isClosed) {
      chat.onDelete();
    }
  }

  final _tags = Expando<String>();

  String? _chatTag(AssistantChatController chat) => _tags[chat];

  /// The signed-in account's conversation, made the first time it is asked
  /// for. Null for a guest.
  AssistantChatController? get chat {
    final uid = currentUid();
    if (uid == null || isClosed) return null;
    if (uid != _uid) _changeAccount(uid);
    final existing = _chat;
    if (existing != null && !existing.isClosed) return existing;
    final tag = 'assistant:$uid';
    final controller = AssistantChatController(
      backend: backend,
      refreshStatus: ({bool force = false}) => refreshStatus(force: force),
      onQuota: applyQuota,
      onUsedUp: _useUpQuota,
      onUnsupported: markUnsupported,
      onEffect: _applyEffect,
      // The server counts the duties it has: what was put in here a moment
      // ago goes first.
      beforeAsking: () => status.value?.dutyAccess == null
          ? null
          : DutySyncService.current?.sendNow(),
    );
    _tags[controller] = tag;
    _chat = Get.put(controller, tag: tag, permanent: true);
    return _chat;
  }

  /// Reads the assistant's state again for [visit] (by default, where the
  /// open chat came from), unless it was read for it a moment ago.
  Future<AssistantStatus?> refreshStatus({
    bool force = false,
    AssistantVisit? visit,
  }) {
    final uid = currentUid();
    if (uid == null || isClosed) return Future.value(null);
    final target = visit ?? this.visit.value;
    final readAt = _statusAt;
    if (!force &&
        readAt != null &&
        _statusVisit == target &&
        DateTime.now().difference(readAt) < const Duration(minutes: 5)) {
      return Future.value(status.value);
    }
    if (_statusRequest case final request? when _statusRequestVisit == target) {
      return request;
    }
    _statusRequestVisit = target;
    late final Future<AssistantStatus?> request;
    request = _readStatus(uid, target).whenComplete(() {
      if (identical(_statusRequest, request)) _statusRequest = null;
    });
    return _statusRequest = request;
  }

  Future<AssistantStatus?> _readStatus(
    String uid,
    AssistantVisit? target,
  ) async {
    final accessChanges = _accessChanges;
    RequestResult<AssistantStatus> result;
    try {
      result = await backend.status(screen: target?.screen, ref: target?.ref);
    } catch (_) {
      result = RequestFail(null);
    }
    if (isClosed || currentUid() != uid) return null;
    switch (result) {
      case RequestSuccess(:final data):
        // What the user chose meanwhile is newer than this answer.
        status.value = accessChanges == _accessChanges
            ? data
            : data.copyWith(dutyAccess: status.value?.dutyAccess);
        _statusAt = DateTime.now();
        _statusVisit = target;
        _setAvailable(!data.switchedOff);
        _scheduleReset(data.quota?.resetsAt);
        return data;
      case RequestFail(:final response):
        // A server from before the assistant.
        if (response?.statusCode == 404) markUnsupported();
        return null;
    }
  }

  /// The server answered without an assistant: its way in goes away.
  void markUnsupported() {
    _setAvailable(false);
  }

  /// Whether the user has a roster here that the assistant can be asked about.
  bool get canAskAboutDuties =>
      status.value?.dutyAccess != null && (DutyStore.current?.isNurse ?? false);

  /// Lets the assistant read the user's roster, or no more. It shows at once,
  /// and is as it was if the server does not take it: false then.
  Future<bool> setDutyAccess(bool isAllowed) async {
    final uid = currentUid();
    final before = status.value?.dutyAccess;
    if (uid == null || before == null) return false;
    _showDutyAccess(isAllowed);
    RequestResult<bool> result;
    try {
      result = await backend.setDutyAccess(isAllowed);
    } catch (_) {
      result = RequestFail(null);
    }
    if (isClosed || currentUid() != uid) return false;
    final isTaken = result is RequestSuccess;
    _showDutyAccess(isTaken ? isAllowed : before);
    return isTaken;
  }

  void _showDutyAccess(bool isAllowed) {
    _accessChanges++;
    status.value = status.value?.copyWith(dutyAccess: isAllowed);
  }

  /// What an answer said is left of today's questions.
  void applyQuota(AssistantQuota quota) {
    final current = status.value;
    if (current != null) status.value = current.copyWith(quota: quota);
    _scheduleReset(quota.resetsAt);
  }

  /// The server would not take another question today, whatever was known
  /// of that.
  void _useUpQuota() {
    final quota = status.value?.quota;
    if (quota != null && !quota.exhausted) applyQuota(quota.usedUp);
  }

  // Today's questions come back at midnight, without the chat reopening.
  void _scheduleReset(DateTime? resetsAt) {
    _resetTimer?.cancel();
    if (resetsAt == null) return;
    final wait = resetsAt.difference(DateTime.now());
    if (wait.isNegative || wait > const Duration(hours: 25)) return;
    _resetTimer = Timer(wait + const Duration(seconds: 2), () {
      if (!isClosed) unawaited(refreshStatus(force: true));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || currentUid() == null) return;
    final readAt = _statusAt;
    if (readAt == null ||
        DateTime.now().difference(readAt) > const Duration(minutes: 10)) {
      unawaited(refreshStatus(force: true));
    }
  }

  /// Opens the chat, from where [visit] says. A guest signs in first.
  Future<void> open({AssistantVisit? visit}) async {
    if (_opening || isClosed) return;
    _opening = true;
    try {
      markIntroduced();
      if (currentUid() == null) {
        await _openLogin();
        if (currentUid() == null) return;
        final found = await refreshStatus(force: true, visit: visit);
        // Not here for this account after all; the way in has gone.
        if (found != null && found.switchedOff) return;
      }
      this.visit.value = visit;
      unawaited(refreshStatus(visit: visit));
      await _openChat(visit);
    } finally {
      _opening = false;
    }
  }

  static Future<void> _openChatRoute(AssistantVisit? visit) async {
    if (Get.currentRoute == Routes.ASSISTANT) return;
    unawaited(Get.toNamed(Routes.ASSISTANT, arguments: visit));
  }
}

/// Brings the app's own lists up to date with what the assistant changed on
/// the server.
abstract final class AssistantAppSync {
  static void apply(AssistantEffect effect) {
    final target = effect.target;
    final separator = target?.indexOf(':') ?? -1;
    final kind = separator > 0 ? target!.substring(0, separator) : null;
    final id = separator > 0
        ? int.tryParse(target!.substring(separator + 1))
        : null;
    final bookmarked = switch (effect.kind) {
      'bookmark' => true,
      'unbookmark' => false,
      _ => null,
    };
    if (bookmarked != null && id != null) {
      switch (kind) {
        case 'event':
          BookmarkSync.event(id, bookmarked);
          return;
        case 'job':
          BookmarkSync.job(id, bookmarked);
          return;
        case 'volunteer':
          BookmarkSync.volunteer(id, bookmarked);
          return;
        case 'company':
          // The company screens read their bookmarks from here.
          final companies = CompanyService.ensureRegistered();
          companies.remember([
            Company(id: id, isBookmarked: bookmarked),
          ], since: companies.mark);
          return;
      }
    }
    if (effect.bookmarks) {
      // Which items changed is not known here: the lists that show
      // bookmarks read them again.
      if (Get.isRegistered<BookmarkViewController>()) {
        unawaited(
          Get.find<BookmarkViewController>().refreshCurrent().catchError(
            (_) {},
          ),
        );
      }
      HomeWidgetService.current?.onBookmarkChanged(isBookmarked: true);
    }
    if (effect.alerts || kind == 'company') {
      CompanyService.alertsChanged();
      if (Get.isRegistered<NotificationSettingsController>()) {
        unawaited(
          Get.find<NotificationSettingsController>()
              .refreshSettings()
              .catchError((_) {}),
        );
      }
    }
  }
}
