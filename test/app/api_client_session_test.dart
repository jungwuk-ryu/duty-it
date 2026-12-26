import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/core/models/event_type_info.dart';
import 'package:duty_it/app/modules/settings/models/alarm_settings.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _User extends Fake implements User {
  _User(this.uid, {this.token});
  @override
  final String uid;
  final Future<String?>? token;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) =>
      token ?? Future.value(uid);
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  AppUser? appUser;
  @override
  Future<void> syncAnalyticsUserId() async {}
}

void main() {
  group('signed-in requests', () {
    const known = AppUser(
      id: 1,
      nickname: 'old',
      alarmSettings: AlarmSettings(push: true),
    );
    const latest = {
      'id': 1,
      'autoAddBookmarkToCalendar': true,
      'alarmSettings': {
        'push': true,
        'bookmark': null,
        'calendar': true,
        'marketing': null,
      },
    };
    late FutureOr<Map<String, Object?>> loginProfile;
    late AuthService auth;
    late ApiClient api;
    late Future<void> Function(HttpRequest) answer;
    late User user;

    setUp(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}/api');
      auth = Get.put<AuthService>(_Auth())..appUser = known;
      addTearDown(Get.reset);
      user = _User('A');
      loginProfile = {'id': 1};
      server.listen((request) async {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/v1/auth/social') {
          expect(request.headers.value('authorization'), isNull);
          expect(await utf8.decoder.bind(request).join(), user.uid);
          request.response.write(
            jsonEncode({'accessToken': 'access', 'user': await loginProfile}),
          );
        } else {
          expect(request.headers.value('authorization'), 'Bearer access');
          await answer(request);
        }
        await request.response.close();
      });
      api = ApiClient(currentFirebaseUser: () => user)..onInit();
      expect(await api.loginAndRefreshToken(), isA<RequestSuccess>());
    });

    Future<RequestResult<AppUser>> edit() =>
        api.updateUserSettings(known.alarmSettings.copyWith(bookmark: true));

    Future<T> data<T>(Future<RequestResult<T>> request) async =>
        (await request as RequestSuccess<T>).data;

    test('legacy and new event types survive the HTTP round trip', () async {
      const types = EventTypeQuery(['SEMINAR', 'INTERNSHIP'], exact: true);
      answer = (request) async {
        expect(request.uri.path, '/api/v2/events');
        expect(request.uri.queryParameters['bookmarked'], 'true');
        expect(request.uri.queryParametersAll['typeCodes'], types.codes);
        expect(request.uri.queryParameters['searchKeyword'], '간호 & 실습');
        request.response.write('''
          {"content":[
            {"id":1,"eventType":"SEMINAR","isBookmarked":true},
            {"id":2,"eventType":"TRAINING","eventTypeCode":"INTERNSHIP",
             "eventTypeName":"실습","startAt":null,"isBookmarked":true,
             "host":{"id":9,"name":"의료원"},"hosts":[{"id":9,"name":"의료원"}]}
          ],"pageInfo":{"hasNext":false,"pageSize":2,"nextCursor":null}}
        ''');
      };
      final page = await data(
        api.getEvents(bookmarked: true, types: types, searchKeyword: '간호 & 실습'),
      );
      expect(page.events.map((event) => event.eventTypeCode), types.codes);
      expect(page.events.last.legacyEventType, 'TRAINING');
      expect(page.events.every((event) => event.isBookmarked), isTrue);
    });

    test('old and nested alarm targets coexist with new fields', () async {
      answer = (request) async {
        expect(request.uri.path, '/api/v2/alarms');
        expect(request.uri.queryParameters['includeVolunteer'], 'true');
        request.response.write('''
          {"content":[
            {"id":3,"type":"EVENT_SUBSCRIPTION_HOST","isRead":true,"event":{"id":5}},
            {"id":4,"type":"JOB_SUBSCRIPTION_COMPANY","isRead":false,
             "subscriptionLabel":"의료원","target":{"targetType":"JOB_POSTING",
             "jobPosting":{"id":6,"wantedTitle":"간호사","sourceType":"OTHER",
             "company":{"id":9,"corpNm":"의료원"}}}}
          ],"pageInfo":{"pageNumber":0,"totalPages":1,"totalElements":2}}
        ''');
      };
      final alerts = await data(api.getNotificationList(0));
      expect(alerts.first.event?.id, 5);
      expect(alerts.last.jobPosting?.companyName, '의료원');
      expect(alerts.last.subscriptionLabel, '의료원');
    });

    test(
      'both bookmark response formats confirm the requested target',
      () async {
        answer = (request) async {
          expect(request.method, 'POST');
          request.response.write(switch (request.uri.path) {
            '/api/v1/bookmarks/1' => '{"isBookmarked":true}',
            '/api/v1/job-bookmarks/2' =>
              '{"jobPostingId":2,"isBookmarked":false}',
            '/api/v1/volunteer-bookmarks/3' =>
              '{"programId":3,"isBookmarked":true}',
            '/api/v1/company-bookmarks/4' =>
              '{"companyId":4,"isBookmarked":false}',
            _ => throw StateError('Unexpected bookmark path'),
          });
        };
        expect(await data(api.toggleBookmark(1)), isTrue);
        expect(await data(api.toggleJobBookmark(2)), isFalse);
        expect(await data(api.toggleVolunteerBookmark(3)), isTrue);
        expect(await data(api.toggleCompanyBookmark(4)), isFalse);
      },
    );

    test(
      'partial settings preserve the cache and cannot be sent back',
      () async {
        expect(auth.appUser, known);
        answer = (request) async {
          expect(request.method, 'GET');
          request.response.write('{"id":1,"alarmSettings":{"push":false}}');
        };
        await api.getCurrentUser();
        expect(await edit(), isA<RequestFail>());
        expect(auth.appUser, known);
      },
    );

    test(
      'an unknown calendar preference cannot turn off a saved one',
      () async {
        auth.appUser = known.copyWith(autoAddBookmarkToCalendar: true);
        loginProfile = {...latest, 'autoAddBookmarkToCalendar': null};
        expect(await api.loginAndRefreshToken(), isA<RequestSuccess>());
        expect(auth.appUser?.autoAddBookmarkToCalendar, isTrue);
        answer = (request) async {
          expect(request.method, 'GET');
          request.response.write(jsonEncode(await loginProfile));
        };
        final settings = auth.appUser!.alarmSettings.copyWith(bookmark: true);
        expect(await api.updateUserSettings(settings), isA<RequestFail>());
      },
    );

    test(
      'only the edited switch changes and a stale read cannot revert it',
      () async {
        final started = Completer<void>();
        final release = Completer<void>();
        const desired = AlarmSettings(
          push: true,
          bookmark: true,
          calendar: true,
        );
        answer = (request) async {
          if (request.method == 'GET') {
            if (!started.isCompleted) {
              started.complete();
              await release.future;
            }
            request.response.write(jsonEncode(latest));
            return;
          }
          expect(auth.appUser, known);
          final sent = jsonDecode(await utf8.decoder.bind(request).join());
          expect(sent, {
            'autoAddBookmarkToCalendar': true,
            'alarmSettings': desired.toJson(),
          });
          request.response.write(jsonEncode({'id': 1, ...sent as Map}));
        };
        final stale = api.getCurrentUser();
        await started.future;
        expect(await edit(), isA<RequestSuccess>());
        release.complete();
        expect(await stale, isA<RequestFail>());
        expect(auth.appUser?.alarmSettings, desired);
      },
    );

    test('a different account or member cannot receive the edit', () async {
      answer = (request) async {
        expect(request.method, 'GET');
        request.response.write(jsonEncode({...latest, 'id': 2}));
      };
      expect(await edit(), isA<RequestFail>());
      answer = (request) async {
        expect(request.method, 'GET');
        user = _User('B');
        request.response.write(jsonEncode(latest));
      };
      expect(await edit(), isA<RequestFail>());
    });

    test('a late login cannot undo a confirmed notification edit', () async {
      final saving = Completer<void>();
      final confirm = Completer<void>();
      final stale = Completer<Map<String, Object?>>();
      answer = (request) async {
        if (request.method == 'GET') {
          request.response.write(jsonEncode(latest));
          return;
        }
        final sent = jsonDecode(await utf8.decoder.bind(request).join());
        saving.complete();
        await confirm.future;
        request.response.write(jsonEncode({'id': 1, ...sent as Map}));
      };
      final updated = edit();
      await saving.future;
      loginProfile = stale.future;
      final refresh = api.loginAndRefreshToken();
      confirm.complete();
      expect(await updated, isA<RequestSuccess>());
      stale.complete(latest);
      expect(await refresh, isA<RequestSuccess>());
      expect(auth.appUser?.alarmSettings.bookmark, isTrue);
    });

    test(
      'a 401 refresh cannot replay the edit for a different member',
      () async {
        var patches = 0;
        answer = (request) async {
          if (request.method == 'GET') {
            request.response.write(jsonEncode(latest));
          } else {
            patches++;
            loginProfile = {'id': 2};
            request.response.statusCode = 401;
          }
        };
        expect(await edit(), isA<RequestFail>());
        expect(patches, 1);
      },
    );

    test('a 401 for the same member still loads their subscriptions', () async {
      var requests = 0;
      answer = (request) async {
        expect(request.uri.path, '/api/v1/subscriptions');
        expect(request.uri.queryParameters['includeVolunteer'], 'true');
        if (++requests == 1) {
          request.response.statusCode = HttpStatus.unauthorized;
        } else {
          request.response.write('''
            [{"id":1,"type":"EVENT_TYPE","eventType":"SEMINAR"},
             {"id":2,"type":"EVENT_TYPE","eventType":"TRAINING",
              "eventTypeCode":"INTERNSHIP","eventTypeName":"실습"},
             {"id":3,"type":"SOMETHING_NEW"}]
          ''');
        }
      };
      final subscriptions = await data(api.getSubscriptions());
      expect(requests, 2);
      expect(subscriptions.map((item) => item.eventTypeCode), [
        'SEMINAR',
        'INTERNSHIP',
      ]);
    });

    test('a 401 refresh cannot toggle bookmarks for a new member', () async {
      var requests = 0;
      answer = (request) async {
        if (++requests == 1) {
          loginProfile = {'id': 2};
          request.response.statusCode = HttpStatus.unauthorized;
        } else {
          request.response.write('{"eventId":7,"isBookmarked":true}');
        }
      };
      expect(await api.toggleBookmark(7), isA<RequestFail>());
      expect(requests, 1);
      expect(auth.appUser?.id, 2);
      expect(await api.toggleBookmark(7), isA<RequestSuccess>());
      expect(requests, 2);
    });

    test('a gateway page cannot confirm nickname and device changes', () async {
      var body = '<html></html>';
      answer = (request) async => request.response.write(body);
      expect(await api.registerDevice('token'), isA<RequestFail>());
      expect(await api.isNicknameAvailable('next'), isA<RequestFail>());
      expect(await api.updateCurrentUserNickname('next'), isA<RequestFail>());
      body = '';
      expect(await api.registerDevice('token'), isA<RequestSuccess>());
      expect(await api.isNicknameAvailable('next'), isA<RequestSuccess>());
      body = '{"id":1,"nickname":"old"}';
      expect(await api.updateCurrentUserNickname('next'), isA<RequestFail>());
      body = '{"id":1,"nickname":"next"}';
      expect(
        await api.updateCurrentUserNickname('next'),
        isA<RequestSuccess>(),
      );
    });
  });

  test('a token arriving after timeout cannot send the mutation', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
    Get.put<AuthService>(_Auth());
    addTearDown(Get.reset);
    final paths = <String>[];
    server.listen((request) async {
      paths.add(request.uri.path);
      request.response.write(
        request.uri.path == '/v1/auth/social'
            ? '{"accessToken":"access","user":{"id":1}}'
            : '{"isBookmarked":true}',
      );
      await request.response.close();
    });
    final token = Completer<String?>();
    final user = _User('A', token: token.future);
    final api = ApiClient(currentFirebaseUser: () => user)..onInit();
    api.httpClient.timeout = const Duration(milliseconds: 30);
    final delayed = await api.toggleBookmark(42) as RequestFail;
    expect(delayed.response?.statusCode, HttpStatus.requestTimeout);
    api.httpClient.timeout = const Duration(seconds: 15);
    token.complete('id-token');
    await api.loginAndRefreshToken();
    final fresh = await api.toggleBookmark(1) as RequestSuccess<bool>;
    expect(fresh.guestFallback, isFalse);
    expect(paths, ['/v1/auth/social', '/v1/bookmarks/1']);
  });

  test(
    'an invalid login cannot replace the profile or authorize deletion',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
      final auth = Get.put<AuthService>(_Auth())
        ..appUser = const AppUser(id: 7);
      addTearDown(Get.reset);
      var body = '';
      server.listen((request) async {
        expect(request.uri.path, '/v1/auth/social');
        request.response.write(body);
        await request.response.close();
      });
      for (body in [
        '{"accessToken":"access","user":{"id":1,"providerId":"B"}}',
        '{"accessToken":"access","user":{"id":1.3}}',
        '{"accessToken":" ","user":{"id":1}}',
        '{"accessToken":"access","tokenType":"Other","user":{"id":1}}',
      ]) {
        final api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();
        expect(await api.loginAndRefreshToken(), isA<RequestFail>());
        expect(await api.withdrawUser(), isA<RequestFail>());
        expect(auth.appUser?.id, 7);
      }
    },
  );

  test('withdrawal needs confirmation before Firebase deletion', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
    Get.put<AuthService>(_Auth());
    addTearDown(Get.reset);
    var status = HttpStatus.ok;
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/v1/auth/social') {
        response.write('{"accessToken":"access","user":{"id":1}}');
      } else {
        expect(request.headers.value('authorization'), 'Bearer access');
        response.statusCode = status;
        if (status != HttpStatus.noContent) response.write('<html></html>');
      }
      await response.close();
    });
    final api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();

    for (status in [HttpStatus.ok, HttpStatus.accepted, HttpStatus.notFound]) {
      expect(await api.withdrawUser(), isA<RequestFail>());
    }
    status = HttpStatus.noContent;
    expect(await api.withdrawUser(), isA<RequestSuccess<void>>());
  });

  group('a token for the assistant', () {
    late HttpServer server;
    late List<int> answers;

    setUp(() async {
      answers = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
      var logins = 0;
      server.listen((request) async {
        final response = request.response;
        response.headers.contentType = ContentType.json;
        final uid = await utf8.decoder.bind(request).join();
        final status = answers.isEmpty ? 200 : answers.removeAt(0);
        response.statusCode = status;
        response.write(
          status == 200
              ? jsonEncode({
                  'accessToken': 'access-$uid-${++logins}',
                  'user': {'id': 1},
                })
              : '{"code":"X","message":"no","timestamp":"2026-12-21"}',
        );
        await response.close();
      });
      Get.put<AuthService>(_Auth());
    });

    tearDown(() async {
      Get.reset();
      await server.close(force: true);
    });

    test('is asked for again, not signed out for, when signing in could not '
        'finish', () async {
      answers = [503];
      final api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();
      await expectLater(
        api.accessToken(),
        throwsA(
          isA<TokenUnavailableException>().having(
            (e) => e.statusCode,
            'statusCode',
            503,
          ),
        ),
      );
      expect(await api.accessToken(), 'access-A-1');
    });

    test('is not had once the server turns the account down', () async {
      final api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();
      expect(await api.accessToken(), 'access-A-1');
      // GetConnect asks once more after a 401 before it gives up.
      answers = [401, 401];
      expect(await api.accessToken(refresh: true), isNull);
    });

    test('keeps widget edits retryable on temporary login failure', () async {
      answers = [503];
      final api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();
      final result = await api.saveAssistantWidgetInputs(1, 'quiz', inputs: {});
      expect((result as RequestFail).response?.statusCode, 503);
    });
  });

  group('a request after signing in failed', () {
    late HttpServer server;
    late List<int> logins;
    late List<String?> headers;
    late ApiClient api;

    /// Signs in as the app starts, which the server answers with [status].
    Future<void> start(int status) async {
      logins = [];
      headers = [];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
      server.listen((request) async {
        final response = request.response;
        response.headers.contentType = ContentType.json;
        if (request.uri.path == '/v1/auth/social') {
          logins.add(response.statusCode = logins.isEmpty ? status : 200);
          response.write(
            response.statusCode == 200
                ? '{"accessToken":"access","user":{"id":1}}'
                : '{"code":"X","message":"no","timestamp":"2026-12-21"}',
          );
        } else {
          headers.add(request.headers.value(HttpHeaders.authorizationHeader));
          response.write(switch (request.uri.path) {
            '/v2/events' =>
              '{"content":[],"pageInfo":{"hasNext":false,"pageSize":0}}',
            '/v1/subscriptions' => '[]',
            '/v1/users/check-nickname' || '/v1/views/7' => '',
            _ => '{"isBookmarked":true}',
          });
        }
        await response.close();
      });
      Get.put<AuthService>(_Auth());
      api = ApiClient(currentFirebaseUser: () => _User('A'))..onInit();
      expect(await api.loginAndRefreshToken(), isA<RequestFail>());
      expect(logins, [status]);
    }

    tearDown(() async {
      Get.reset();
      await server.close(force: true);
    });

    test(
      'for now signs in again rather than going out as a guest\'s',
      () async {
        await start(503);
        await Future.wait([api.toggleBookmark(7), api.toggleBookmark(8)]);
        expect(headers, ['Bearer access', 'Bearer access']);
        expect(logins, [503, 200]);
      },
    );

    test('for good still allows public browsing as a guest', () async {
      await start(403);
      expect(await api.isNicknameAvailable('next'), isA<RequestSuccess>());
      await api.increaseViewCount(7);
      final public = await api.getEvents() as RequestSuccess;
      expect(public.guestFallback, isTrue);
      expect(headers, [null, null, null]);
      expect(logins, [403]);
    });

    test('cannot send anonymous requests on behalf of a member', () async {
      await start(403);
      expect(await api.withdrawUser(), isA<RequestFail>());
      expect(await api.getEvents(bookmarked: true), isA<RequestFail>());
      expect(await api.getSubscriptions(), isA<RequestFail>());
      expect(await api.deleteSubscription(1), isA<RequestFail>());
      expect(await api.getNotificationList(0), isA<RequestFail>());
      expect(await api.readAllNotification(), isA<RequestFail>());
      expect(await api.toggleBookmark(7), isA<RequestFail>());
      expect(await api.toggleJobBookmark(7), isA<RequestFail>());
      expect(await api.toggleVolunteerBookmark(7), isA<RequestFail>());
      expect(await api.toggleCompanyBookmark(7), isA<RequestFail>());
      expect(await api.getAssistantHistory(), isA<RequestFail>());
      expect(
        await api.getJobPostingsForCalendar(
          year: 2026,
          month: 12,
          bookmarked: true,
        ),
        isA<RequestFail>(),
      );
      expect(headers, isEmpty);
    });
  });

  for (final nextUid in ['A', 'B']) {
    test(
      'a delayed 401 cannot replay a bookmark after signing in again as $nextUid',
      () async {
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));
        dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
        final logout = Completer<void>();
        final sent = Completer<void>();
        final headers = <String?>[];
        var loginCount = 0;
        server.listen((request) async {
          final response = request.response;
          response.headers.contentType = ContentType.json;
          if (request.uri.path == '/v1/auth/social') {
            final uid = await utf8.decoder.bind(request).join();
            response.write(
              jsonEncode({
                'accessToken': 'access-$uid-${++loginCount}',
                'user': {'id': uid == 'A' ? 1 : 2},
              }),
            );
          } else {
            headers.add(request.headers.value(HttpHeaders.authorizationHeader));
            if (headers.length == 1) {
              sent.complete();
              await logout.future;
            }
            if (headers.length == 1 ||
                request.headers.value(HttpHeaders.authorizationHeader) ==
                    null ||
                request.uri.path.endsWith('/9')) {
              response.statusCode = 401;
              response.write(
                '{"code":"UNAUTHORIZED","message":"expired","timestamp":"2026-11-06"}',
              );
            } else {
              response.write('{"isBookmarked":true}');
            }
          }
          await response.close();
        });

        User? user = _User('A');
        Get.put<AuthService>(_Auth());
        addTearDown(Get.reset);
        final api = ApiClient(currentFirebaseUser: () => user)..onInit();
        expect(await api.loginAndRefreshToken(), isA<RequestSuccess>());
        final oldMutation = api.toggleBookmark(9);
        await sent.future;
        if (nextUid == 'A') api.invalidateSession(); // Normal logout.
        user = _User(nextUid);
        // The first request of a new session cannot borrow the old bearer;
        // it waits for its own instead of going out anonymous.
        expect(await api.toggleBookmark(7), isA<RequestSuccess>());
        logout.complete();
        expect(await oldMutation, isA<RequestFail>());
        expect(await api.toggleBookmark(8), isA<RequestSuccess>());
        expect(headers, [
          'Bearer access-A-1',
          'Bearer access-$nextUid-2',
          'Bearer access-$nextUid-2',
        ]);
      },
    );
  }
}
