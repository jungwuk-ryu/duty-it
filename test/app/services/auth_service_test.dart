import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/push_token_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_firebase_auth.dart';

class _Auth extends FakeFirebaseAuth {
  final signOuts = <String?>[];
  bool failSignOut = false;
  bool failListen = false;

  @override
  Stream<User?> authStateChanges() {
    if (failListen) throw StateError('auth plugin unavailable');
    return super.authStateChanges();
  }

  @override
  Future<void> signOut() async {
    signOuts.add(currentUser?.uid);
    if (failSignOut) throw StateError('sign-out unavailable');
    signInAs(null);
  }
}

class _User extends Fake implements User {
  _User(this.uid, this.onDelete);

  @override
  final String uid;
  final Future<void> Function() onDelete;

  @override
  Future<void> delete() => onDelete();
}

class _Api extends ApiClient {
  final started = Completer<void>();
  final answer = Completer<RequestResult<void>>();
  bool invalidated = false;

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<RequestResult<void>> withdrawUser() {
    started.complete();
    return answer.future;
  }

  @override
  void invalidateSession() => invalidated = true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const authBoxName = 'authServiceTestBox';
  late _Auth auth;

  setUpAll(() async {
    await LocalBox.init(authBoxName);
  });

  setUp(() async {
    Get.reset();
    auth = _Auth()..signInAs('A');
    await LocalBox(authBoxName).erase();
  });

  tearDown(() async {
    Get.reset();
    await auth.changes.close();
  });

  test('retry after a failed auth listener uses the current account', () async {
    await LocalBox(
      authBoxName,
    ).write('app_user', {'uid': 'A', 'profile': const AppUser(id: 1).toJson()});
    final service = AuthService(
      firebaseAuth: auth,
      storageFactory: (_) => LocalBox(authBoxName),
      analyticsUserIdSetter: (_) async {},
    );
    auth.failListen = true;
    expect(() => Get.put(service, permanent: true), throwsStateError);
    auth
      ..failListen = false
      ..signInAs('B');
    final active = Get.find<AuthService>();
    expect(active.profileUid, 'B');
    expect(active.appUser, isNull);
    auth.signInAs('C');
    expect(active.profileUid, 'C');
  });

  group('leaving an account', () {
    late AuthService service;
    late _Api api;
    late List<String> deleted;

    setUp(() {
      deleted = [];
      auth.currentUser = _User('A', () async {
        deleted.add('A');
        auth.signInAs(null);
      });
      Get.put<ApiClient>(api = _Api());
      service = Get.put(
        AuthService(
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (_) async {},
        ),
      )..appUser = const AppUser(id: 1);
    });

    void switchAccount() {
      auth.currentUser = _User('B', () async => deleted.add('B'));
      auth.changes.add(auth.currentUser);
      service.appUser = const AppUser(id: 2);
    }

    test('a switch before the DELETE cancels withdrawal', () async {
      final result = service.withdraw();
      switchAccount();
      expect(await result, isFalse);
      expect(api.started.isCompleted, isFalse);
      expect(service.appUser?.id, 2);
    });

    test(
      'rejoining during device removal cancels DELETE and resumes push',
      () async {
        final registrations = <int?>[];
        Get.put(
          PushTokenService(
            currentUid: () => auth.currentUser?.uid,
            authChanges: const Stream.empty(),
            tokenChanges: const Stream.empty(),
            loadToken: () async => 'token',
            register: (_) async {
              registrations.add(service.appUser?.id);
              return true;
            },
            unregister: (_) async {
              service.appUser = const AppUser(id: 2);
              return true;
            },
            deleteToken: () async {},
          ),
        );
        await pumpEventQueue();
        api.answer.complete(RequestSuccess<void>(null));
        expect(await service.withdraw(), isFalse);
        await pumpEventQueue();
        expect(registrations, [1, 2]);
        expect(api.started.isCompleted, isFalse);
        expect(service.appUser?.id, 2);
        expect(deleted, isEmpty);
      },
    );

    test(
      'a late DELETE never removes a new membership on the same UID',
      () async {
        final result = service.withdraw();
        await api.started.future;
        service.appUser = const AppUser(id: 2);
        api.answer.complete(RequestSuccess<void>(null));
        expect(await result, isFalse);
        expect(api.invalidated, isFalse);
        expect(deleted, isEmpty);
        expect(service.appUser?.id, 2);
      },
    );

    test(
      'a failed native delete leaves a replacement membership alone',
      () async {
        auth.currentUser = _User('A', () async {
          service.appUser = const AppUser(id: 2);
          throw StateError('native delete failed');
        });
        api.answer.complete(RequestSuccess<void>(null));
        expect(await service.withdraw(), isFalse);
        expect(auth.signOuts, isEmpty);
        expect(service.appUser?.id, 2);
      },
    );

    test('a late success cannot delete or clear the next account', () async {
      final result = service.withdraw();
      await api.started.future;
      switchAccount();
      api.answer.complete(RequestSuccess<void>(null));
      expect(await result, isFalse);
      expect(api.invalidated, isFalse);
      expect(deleted, isEmpty);
      expect(auth.signOuts, isEmpty);
      expect(service.appUser?.id, 2);
    });

    test('failure to delete cannot sign out a different user', () async {
      auth.currentUser = _User('A', () async {
        switchAccount();
        throw StateError('native delete failed');
      });
      api.answer.complete(RequestSuccess<void>(null));
      expect(await service.withdraw(), isFalse);
      expect(auth.signOuts, isEmpty);
      expect(service.appUser?.id, 2);
    });

    test('a failed Firebase delete signs out the original account', () async {
      auth.currentUser = _User('A', () async => throw StateError('denied'));
      api.answer.complete(RequestSuccess<void>(null));
      expect(await service.withdraw(), isTrue);
      expect(auth.signOuts, ['A']);
      expect(service.appUser, isNull);
    });

    test(
      'a failed sign-out after withdrawal retires the old profile',
      () async {
        auth.currentUser = _User('A', () async => throw StateError('denied'));
        auth.failSignOut = true;
        api.answer.complete(RequestSuccess<void>(null));
        expect(await service.withdraw(), isFalse);
        expect(auth.signOuts, ['A']);
        expect(service.appUser, isNull);
        expect(LocalBox(authBoxName).hasData('app_user'), isFalse);
        expect(await service.withdraw(), isFalse);
      },
    );

    test('an unconfirmed withdrawal leaves the member signed in', () async {
      api.answer.complete(RequestFail(null));
      expect(await service.withdraw(), isFalse);
      expect(api.invalidated, isFalse);
      expect(deleted, isEmpty);
      expect(service.appUser?.id, 1);
    });

    test('withdrawal completes without replaying a sign-out event', () async {
      api.answer.complete(RequestSuccess<void>(null));
      expect(await service.withdraw(), isTrue);
      expect(api.invalidated, isTrue);
      expect(deleted, ['A']);
      expect(service.appUser, isNull);
    });

    test('a switch during logout leaves the next account signed in', () async {
      final action = service.logout();
      switchAccount();
      await expectLater(action, throwsStateError);
      expect(auth.signOuts, isEmpty);
      expect(service.appUser?.id, 2);
    });

    test('logout completes without replaying a sign-out event', () async {
      await service.logout();
      expect(auth.signOuts, ['A']);
      expect(service.appUser, isNull);
    });

    test('a sign-in the server ended is left on this phone alone', () async {
      service.endedByServer(SessionEnd.expired);
      expect(service.sessionEnd.value, SessionEnd.expired);
      await service.leaveEndedSession();
      expect(api.invalidated, isTrue);
      expect(auth.signOuts, ['A']);
      expect(service.appUser, isNull);
    });

    test('a switch keeps the next account out of an ended sign-in', () async {
      final action = service.leaveEndedSession();
      switchAccount();
      await expectLater(action, throwsStateError);
      expect(auth.signOuts, isEmpty);
      expect(service.appUser?.id, 2);
    });
  });

  test('loads app user when login state is true and cache is empty', () async {
    var loadCount = 0;
    final service = Get.put(
      AuthService(
        currentUserLoader: () async {
          loadCount++;
          return RequestSuccess(AppUser(id: 1, nickname: '듀잇'));
        },
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (_) async {},
      ),
    );

    final user = await service.ensureAppUserLoaded();

    expect(user?.id, 1);
    expect(service.appUser?.nickname, '듀잇');
    expect(loadCount, 1);
  });

  test('deduplicates concurrent app user loads', () async {
    var loadCount = 0;
    final service = Get.put(
      AuthService(
        currentUserLoader: () async {
          loadCount++;
          await Future<void>.delayed(const Duration(milliseconds: 10));
          return RequestSuccess(const AppUser(id: 7));
        },
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (_) async {},
      ),
    );

    final results = await Future.wait([
      service.ensureAppUserLoaded(),
      service.ensureAppUserLoaded(),
    ]);

    expect(results[0]?.id, 7);
    expect(results[1]?.id, 7);
    expect(loadCount, 1);
  });

  test('skips loading when login state is false', () async {
    var loadCount = 0;
    final service = Get.put(
      AuthService(
        currentUserLoader: () async {
          loadCount++;
          return RequestSuccess(const AppUser(id: 3));
        },
        firebaseAuth: auth..signInAs(null),
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (_) async {},
      ),
    );

    final user = await service.ensureAppUserLoaded();

    expect(user, isNull);
    expect(loadCount, 0);
  });

  test('the sign-in service comes from Firebase when none is stored', () async {
    auth.signInAs('A', provider: 'apple.com');
    final service = Get.put(
      AuthService(
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (_) async {},
      ),
    );
    expect(service.getLastUsedProvider(), SocialProvider.apple);

    await LocalBox(authBoxName).write('last_used_provider', 'google');
    expect(service.getLastUsedProvider(), SocialProvider.google);
  });

  test(
    'a malformed cache cannot select a provider or truncate a member ID',
    () async {
      auth.signInAs('A', provider: 'apple.com');
      final box = LocalBox(authBoxName);
      await box.write('last_used_provider', 1);
      await box.write('app_user', {
        'uid': 'A',
        'profile': {'id': 42.5},
      });
      final service = Get.put(
        AuthService(
          firebaseAuth: auth,
          storageFactory: (_) => box,
          analyticsUserIdSetter: (_) async {},
          currentUserLoader: () async => RequestSuccess(const AppUser(id: 7)),
        ),
      );

      expect(service.getLastUsedProvider(), SocialProvider.apple);
      expect(service.appUser, isNull);
      expect((await service.ensureAppUserLoaded())?.id, 7);
    },
  );

  test('restores the shared member ID from an authenticated cache', () async {
    await LocalBox(authBoxName).write('app_user', {
      'uid': 'A',
      'profile': const AppUser(id: 42, email: 'private@example.test').toJson(),
    });
    final ids = <String?>[];
    final service = Get.put(
      AuthService(
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (id) async {
          ids.add(id);
        },
      ),
    );

    await service.syncAnalyticsUserId();
    expect(ids, ['42']);
  });

  test(
    'clears a persisted Analytics ID for a guest with a stale cache',
    () async {
      await LocalBox(authBoxName)
          .write('app_user', const AppUser(id: 42).toJson());
      final ids = <String?>[];
      final service = Get.put(
        AuthService(
          firebaseAuth: auth..signInAs(null),
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            ids.add(id);
          },
        ),
      );

      await service.syncAnalyticsUserId();
      expect(service.appUser, isNull);
      expect(ids, [null]);
    },
  );

  test(
    'never restores a profile saved by another uid or one with no owner',
    () async {
      final box = LocalBox(authBoxName);
      const privateProfile = AppUser(id: 42, email: 'private@example.test');
      for (final stale in [
        {'uid': 'A', 'profile': privateProfile.toJson()},
        privateProfile.toJson(),
      ]) {
        await box.write('app_user', stale);
        auth.signInAs('B');
        final ids = <String?>[];
        final service = Get.put(
          AuthService(
            firebaseAuth: auth,
            storageFactory: (_) => box,
            analyticsUserIdSetter: (id) async => ids.add(id),
          ),
        );
        await service.syncAnalyticsUserId();
        expect(service.appUser, isNull);
        expect(box.hasData('app_user'), isFalse);
        expect(ids, [null]);
        await Get.delete<AuthService>(force: true);
      }
    },
  );

  test('account switch starts a fresh profile load without waiting for the previous uid', () async {
    final pendingA = Completer<RequestResult<AppUser>>();
    final pendingB = Completer<RequestResult<AppUser>>();
    final ids = <String?>[];
    var loads = 0;
    final service = Get.put(
      AuthService(
        firebaseAuth: auth,
        currentUserLoader: () =>
            ++loads == 1 ? pendingA.future : pendingB.future,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (id) async => ids.add(id),
      ),
    );

    final old = service.ensureAppUserLoaded();
    auth.signInAs('B');
    final current = service.ensureAppUserLoaded();
    expect(loads, 2);
    pendingA.complete(RequestSuccess(const AppUser(id: 42)));
    expect(await old, isNull);
    expect(service.appUser, isNull);
    expect(LocalBox(authBoxName).hasData('app_user'), isFalse);
    pendingB.complete(RequestSuccess(const AppUser(id: 84)));
    expect((await current)?.id, 84);
    expect(ids, [null, '84']);
    final saved = LocalBox(authBoxName).read('app_user');
    expect(saved['uid'], 'B');
    expect(saved['profile']['id'], 84);
    auth.signInAs(null);
    expect(service.appUser, isNull);
    expect(LocalBox(authBoxName).hasData('app_user'), isFalse);
  });

  test(
    'cached profile reads recheck the account after a delayed analytics call',
    () async {
      final writing = Completer<void>();
      final release = Completer<void>();
      final service = Get.put(
        AuthService(
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            if (id == '42') {
              writing.complete();
              await release.future;
            }
          },
        ),
      );
      service.appUser = const AppUser(id: 42);
      final read = service.ensureAppUserLoaded();
      await writing.future;
      auth.signInAs('B');
      expect(service.appUser, isNull);
      service.appUser = const AppUser(id: 84);
      release.complete();
      expect(await read, isNull);
      await service.syncAnalyticsUserId();
    },
  );

  test('waits for identity before returning a loaded member', () async {
    final ids = <String?>[];
    final service = Get.put(
      AuthService(
        currentUserLoader: () async => RequestSuccess(const AppUser(id: 42)),
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (id) async {
          ids.add(id);
        },
      ),
    );

    await service.ensureAppUserLoaded();
    service.appUser = const AppUser(id: 42, nickname: 'changed');
    await service.syncAnalyticsUserId();
    expect(ids, [null, '42']);
  });

  test(
    'serializes a slow identity update before account switch and logout',
    () async {
      final ids = <String?>[];
      final pending = Completer<void>();
      final started = Completer<void>();
      final service = Get.put(
        AuthService(
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            if (id == '42') {
              started.complete();
              await pending.future;
            }
            ids.add(id);
          },
        ),
      );
      await service.syncAnalyticsUserId();

      service.appUser = const AppUser(id: 42);
      await started.future;
      service.appUser = const AppUser(id: 84);
      service.appUser = null;
      final cleared = service.syncAnalyticsUserId();
      pending.complete();
      await cleared;
      expect(ids, [null, '42', '84', null]);
    },
  );

  test(
    'an Analytics failure does not fail login or prevent clearing',
    () async {
      final ids = <String?>[];
      final service = Get.put(
        AuthService(
          currentUserLoader: () async => RequestSuccess(const AppUser(id: 42)),
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            if (id == '42') throw StateError('Analytics unavailable');
            ids.add(id);
          },
        ),
      );

      expect((await service.ensureAppUserLoaded())?.id, 42);
      service.appUser = null;
      await service.syncAnalyticsUserId();
      expect(ids.last, isNull);
    },
  );

  test(
    'a hung Analytics call releases startup and keeps native order',
    () async {
      final delay = Completer<void>();
      final ids = <String?>[];
      final service = Get.put(
        AuthService(
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            if (id == null) await delay.future;
            ids.add(id);
          },
        ),
      );
      await service.syncAnalyticsUserId().timeout(const Duration(seconds: 5));

      service.appUser = const AppUser(id: 42);
      await Future<void>.delayed(Duration.zero);
      expect(ids, isEmpty);
      delay.complete();
      await service.syncAnalyticsUserId();
      expect(ids, [null, '42']);
    },
  );

  test(
    'a member load completed after logout cannot restore its identity',
    () async {
      final pending = Completer<RequestResult<AppUser>>();
      final ids = <String?>[];
      final service = Get.put(
        AuthService(
          currentUserLoader: () => pending.future,
          firebaseAuth: auth,
          storageFactory: (_) => LocalBox(authBoxName),
          analyticsUserIdSetter: (id) async {
            ids.add(id);
          },
        ),
      );

      final loaded = service.ensureAppUserLoaded();
      auth.signInAs(null);
      service.appUser = null;
      pending.complete(RequestSuccess(const AppUser(id: 42)));
      expect(await loaded, isNull);
      await service.syncAnalyticsUserId();
      expect(ids, [null]);
    },
  );

  test('a previous member load cannot replace a new account', () async {
    final pending = Completer<RequestResult<AppUser>>();
    final ids = <String?>[];
    final service = Get.put(
      AuthService(
        currentUserLoader: () => pending.future,
        firebaseAuth: auth,
        storageFactory: (_) => LocalBox(authBoxName),
        analyticsUserIdSetter: (id) async {
          ids.add(id);
        },
      ),
    );

    final loaded = service.ensureAppUserLoaded();
    service.appUser = const AppUser(id: 84);
    pending.complete(RequestSuccess(const AppUser(id: 42)));
    expect((await loaded)?.id, 84);
    await service.syncAnalyticsUserId();
    expect(ids.last, '84');
    expect(ids, isNot(contains('42')));
  });
}
