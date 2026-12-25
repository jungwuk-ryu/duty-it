import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/settings/models/notification_subscription.dart';
import 'package:duty_it/app/services/event_subscription_prompt_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _Account {
  String? uid = 'A';
  final seen = <String>{};
  final changes = StreamController<String?>.broadcast();
  int reads = 0;
  Future<RequestResult<List<NotificationSubscription>>> Function()? fetch;
  bool storageFails = false;
  bool sessionReady = true;

  EventSubscriptionPromptService service() => EventSubscriptionPromptService(
    currentUid: () => uid,
    authChanges: changes.stream,
    isSessionReady: () => sessionReady,
    hasSeen: (uid) async => seen.contains(uid),
    markSeen: (uid) async {
      if (storageFails) throw StateError('storage unavailable');
      seen.add(uid);
    },
    loadSubscriptions: () async {
      reads++;
      return await fetch?.call() ?? RequestSuccess([]);
    },
  );
}

void main() {
  late _Account account;
  setUp(() => account = _Account());
  tearDown(() => account.changes.close());

  test(
    'a provider session does not count as a completed server login',
    () async {
      account.sessionReady = false;
      final service = account.service();
      expect(await service.claim(canPresent: () => true), isFalse);
      expect(account.reads, 0);
      expect(account.seen, isEmpty);
      account.sessionReady = true;
      expect(await service.claim(canPresent: () => true), isTrue);
    },
  );

  test(
    'an earlier dismissal remains respected after updating or signing in again',
    () async {
      account.seen.add('A');
      expect(await account.service().claim(canPresent: () => true), isFalse);
      expect(account.reads, 0);
    },
  );

  test(
    'guests and an unavailable foreground do not fetch or consume the offer',
    () async {
      final service = account.service();
      account.uid = null;
      expect(await service.claim(canPresent: () => true), isFalse);
      account.uid = 'A';
      expect(await service.claim(canPresent: () => false), isFalse);
      expect(account.reads, 0);
      expect(account.seen, isEmpty);
      expect(await service.claim(canPresent: () => true), isTrue);
    },
  );

  test('an eligible account is durably claimed only once, across service recreation', () async {
    expect(await account.service().claim(canPresent: () => true), isTrue);
    expect(await account.service().claim(canPresent: () => true), isFalse);
    expect(account.reads, 1);
    account.uid = 'B';
    expect(await account.service().claim(canPresent: () => true), isTrue);
    expect(account.seen, {'A', 'B'});
  });

  for (final type in NotificationSubscriptionType.values) {
    test('existing $type subscriptions determine eligibility', () async {
      account.fetch = () async =>
          RequestSuccess([NotificationSubscription(id: 1, type: type)]);
      expect(
        await account.service().claim(canPresent: () => true),
        !type.isEvent,
      );
      expect(account.seen, {'A'});
    });
  }

  test(
    'a failed subscription request is quiet and does not mean no subscriptions',
    () async {
      account.fetch = () async => RequestFail(null);
      final service = account.service();
      expect(await service.claim(canPresent: () => true), isFalse);
      expect(await service.claim(canPresent: () => true), isFalse);
      expect(account.reads, 1);
      expect(account.seen, isEmpty);
    },
  );

  test('concurrent browse notifications cannot claim two dialogs', () async {
    final response = Completer<RequestResult<List<NotificationSubscription>>>();
    account.fetch = () => response.future;
    final service = account.service();
    final first = service.claim(canPresent: () => true);
    await Future<void>.delayed(Duration.zero);
    expect(await service.claim(canPresent: () => true), isFalse);
    response.complete(RequestSuccess([]));
    expect(await first, isTrue);
    expect(account.reads, 1);
  });

  test(
    'an account switch drops a late result without marking the next account',
    () async {
      final response =
          Completer<RequestResult<List<NotificationSubscription>>>();
      account.fetch = () => response.future;
      final first = account.service().claim(canPresent: () => true);
      await Future<void>.delayed(Duration.zero);
      account.uid = 'B';
      response.complete(RequestSuccess([]));
      expect(await first, isFalse);
      expect(account.seen, isEmpty);
    },
  );

  test(
    'leaving the page while loading does not show a delayed modal',
    () async {
      var visible = true;
      final response =
          Completer<RequestResult<List<NotificationSubscription>>>();
      account.fetch = () => response.future;
      final first = account.service().claim(canPresent: () => visible);
      await Future<void>.delayed(Duration.zero);
      visible = false;
      response.complete(RequestSuccess([]));
      expect(await first, isFalse);
      expect(account.seen, isEmpty);
    },
  );

  test('storage failure cannot produce a recurring promotion', () async {
    account.storageFails = true;
    final service = account.service();
    expect(await service.claim(canPresent: () => true), isFalse);
    expect(await service.claim(canPresent: () => true), isFalse);
    expect(account.reads, 1);
  });
}
