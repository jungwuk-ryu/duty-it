import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:get/get.dart';

/// Claims a single introduction per account on this installation.
/// An unavailable subscription list is never treated as an empty one.
class EventSubscriptionPromptService extends GetxService {
  EventSubscriptionPromptService({
    required this.currentUid,
    required this.authChanges,
    required this.hasSeen,
    required this.markSeen,
    required this.loadSubscriptions,
    bool Function()? isSessionReady,
  }) : isSessionReady = isSessionReady ?? (() => true);

  factory EventSubscriptionPromptService.firebase(ApiClient api) {
    final auth = FirebaseAuth.instance;
    Future<LocalBox>? storage;
    Future<LocalBox> box() => storage ??= () async {
      await LocalBox.init('eventSubscriptionIntro');
      return LocalBox('eventSubscriptionIntro');
    }();
    return EventSubscriptionPromptService(
      currentUid: () => auth.currentUser?.uid,
      authChanges: auth.authStateChanges().map((user) => user?.uid),
      isSessionReady: () => Get.find<AuthService>().appUser != null,
      hasSeen: (uid) async =>
          (await box()).read<bool>('introduced:$uid') ?? false,
      markSeen: (uid) async => (await box()).write('introduced:$uid', true),
      loadSubscriptions: () => api.getSubscriptions(),
    );
  }

  final String? Function() currentUid;
  final Stream<String?> authChanges;
  final bool Function() isSessionReady;
  final Future<bool> Function(String uid) hasSeen;
  final Future<void> Function(String uid) markSeen;
  final Future<RequestResult<List<NotificationSubscription>>> Function()
  loadSubscriptions;

  final _attempted = <String>{};
  bool _checking = false;

  Future<bool> claim({required bool Function() canPresent}) async {
    final uid = currentUid();
    if (isClosed || uid == null || _checking || _attempted.contains(uid)) {
      return false;
    }
    if (!isSessionReady() || !canPresent()) return false;
    _checking = true;
    _attempted.add(uid);
    bool sameAccount() => !isClosed && currentUid() == uid && isSessionReady();
    try {
      if (await hasSeen(uid) || !sameAccount() || !canPresent()) return false;
      final result = await loadSubscriptions().timeout(
        const Duration(seconds: 15),
      );
      if (!sameAccount() ||
          result is! RequestSuccess<List<NotificationSubscription>>) {
        return false;
      }
      if (result.data.any((subscription) => subscription.type.isEvent)) {
        // Someone who already uses the feature needs no later introduction,
        // including after they decide to remove their subscriptions.
        await markSeen(uid);
        return false;
      }
      if (!canPresent()) return false;
      // Persist before presentation, so every dismissal path has the same
      // behavior even if the app is closed while the dialog is visible.
      await markSeen(uid);
      return sameAccount() && canPresent();
    } catch (_) {
      // A promotion must not interrupt browsing on network/storage failure.
      return false;
    } finally {
      _checking = false;
    }
  }
}
