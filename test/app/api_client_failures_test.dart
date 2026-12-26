import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../helpers/fake_crashlytics.dart';

class _User extends Fake implements User {
  _User({this.token = 'id-token'});
  final String? token;

  @override
  String get uid => 'A';

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => token;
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
  late FakeCrashlytics crashlytics;
  late HttpServer server;
  late ApiClient api;
  late Future<void> Function(HttpRequest request) answer;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // The binding answers every request with 400 instead of sending it.
    HttpOverrides.global = null;
    crashlytics = await FakeCrashlytics.install();
  });

  setUp(() async {
    crashlytics.reports.clear();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/v1/auth/social') {
        request.response.write('{"accessToken":"access","user":{"id":1}}');
        await request.response.close();
        return;
      }
      expect(request.headers.value('authorization'), 'Bearer access');
      await answer(request);
    });
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
    Get.put<AuthService>(_Auth());
    addTearDown(Get.reset);
    api = ApiClient(currentFirebaseUser: () => _User())..onInit();
    expect(await api.loginAndRefreshToken(), isA<RequestSuccess>());
  });
  tearDown(() => server.close(force: true));

  test('a server out of reach says to check the connection', () async {
    await server.close(force: true);

    final result = await api.toggleBookmark(1) as RequestFail;

    expect(result.response?.statusCode, 0);
    expect(result.serverFail?.message, '네트워크 연결을 확인해 주세요.');
    expect(crashlytics.reports, isEmpty);
  });

  test('a server too slow to answer says so', () async {
    final hold = Completer<void>();
    addTearDown(hold.complete);
    answer = (request) => hold.future;
    api.httpClient.timeout = const Duration(milliseconds: 50);

    final result = await api.toggleBookmark(1) as RequestFail;

    expect(result.response?.statusCode, 408);
    expect(result.serverFail?.message, '요청 시간이 초과되었습니다.');
  });

  test('what is gone already counts as deleted', () async {
    var status = HttpStatus.notFound;
    var body = '';
    answer = (request) {
      request.response.statusCode = status;
      request.response.write(body);
      return request.response.close();
    };

    for (final delete in [api.deleteNotification, api.deleteSubscription]) {
      status = HttpStatus.notFound;
      body = '';
      final result = await delete(3);
      expect(result, isA<RequestSuccess<bool>>());
      expect((result as RequestSuccess<bool>).data, isTrue);

      body = '<html>Unknown route</html>';
      expect(await delete(3), isA<RequestFail>());
      body = '{"code":"NOT_FOUND","timestamp":"2026-12-26"}';
      expect(await delete(3), isA<RequestSuccess<bool>>());

      status = HttpStatus.internalServerError;
      expect(await delete(3), isA<RequestFail>());
    }
  });

  test('an answer that stalls halfway is given up on', () async {
    final hold = Completer<void>();
    addTearDown(hold.complete);
    answer = (request) async {
      request.response.write('{"isBook');
      await request.response.flush();
      await hold.future;
    };
    api.httpClient.timeout = const Duration(milliseconds: 50);

    final result = await api
        .toggleBookmark(1)
        .timeout(const Duration(seconds: 5));

    expect((result as RequestFail).response?.statusCode, 408);
  });

  test('a 2xx gateway page is not confirmation of a mutation', () async {
    var status = HttpStatus.ok;
    answer = (request) {
      request.response.statusCode = status;
      if (status != HttpStatus.noContent) {
        request.response.write('<html>Log in again</html>');
      }
      return request.response.close();
    };
    for (final mutate in [
      () => api.deleteSubscription(3),
      () => api.deleteNotification(7),
      api.deleteAllAssistantMemories,
      api.readAllNotification,
      () => api.setAssistantMemoryEnabled(false),
    ]) {
      for (status in [HttpStatus.ok, HttpStatus.accepted]) {
        final result = await mutate();
        expect((result as RequestFail).serverFail?.code, 'DECODE_ERROR');
      }
      status = HttpStatus.noContent;
      final result = await mutate();
      expect((result as RequestSuccess<bool>).data, isTrue);
    }
  });

  test('malformed bodies neither throw nor reach crash reports', () async {
    var status = HttpStatus.ok;
    answer = (request) {
      request.response.statusCode = status;
      request.response.write('<html>private-response</html>');
      return request.response.close();
    };
    final result = await api.toggleBookmark(2) as RequestFail;
    expect(result.serverFail?.code, 'DECODE_ERROR');
    status = HttpStatus.badGateway;
    final gateway = await api.getSubscriptions() as RequestFail;
    expect(gateway.response?.statusCode, status);
    expect(gateway.serverFail, isNull);
    expect(crashlytics.reports.join(), isNot(contains('private-response')));
  });

  test('a widget edit needs a revision for the right answer', () async {
    var body = '';
    answer = (request) {
      request.response.write(body);
      return request.response.close();
    };
    Future<RequestResult<int>> save() =>
        api.saveAssistantWidgetInputs(7, 'quiz', inputs: {'answer': 42});
    for (body in [
      '{}',
      '{"revision":0}',
      '{"revision":2.2}',
      '{"revision":3,"turnId":8}',
      '{"revision":3,"widgetId":"other"}',
    ]) {
      expect(await save(), isA<RequestFail>());
    }
    body = '{"revision":3,"turnId":7,"widgetId":"quiz"}';
    expect((await save() as RequestSuccess<int>).data, 3);
  });

  test('malformed history and memories cannot replace the last list', () async {
    var body = '{}';
    answer = (request) {
      request.response.write(body);
      return request.response.close();
    };
    expect(await api.getAssistantMemories(), isA<RequestFail>());
    expect(await api.getAssistantHistory(), isA<RequestFail>());
    body = '{"enabled":false,"items":[{"id":3}]}';
    expect(await api.getAssistantMemories(), isA<RequestFail>());
    body = '{"enabled":false,"items":[]}';
    expect(await api.getAssistantMemories(), isA<RequestSuccess>());
    body = '{"items":[{"turnId":4}],"hasMore":true,"nextBefore":4}';
    expect(await api.getAssistantHistory(before: 4), isA<RequestFail>());
    expect(await api.getAssistantHistory(before: 5), isA<RequestSuccess>());
  });

  test('a device is not registered without its account, for no reason to '
      'show', () async {
    final signedOut = ApiClient(currentFirebaseUser: () => _User(token: null))
      ..onInit();
    final result = await signedOut.registerDevice('token') as RequestFail;

    expect(result.response, isNull);
    expect(result.serverFail, isNull);
  });

  test('an answer with nothing in it is not reported as broken', () async {
    for (final status in [HttpStatus.notModified, HttpStatus.badGateway]) {
      answer = (request) {
        request.response.statusCode = status;
        return request.response.close();
      };

      final result = await api.toggleBookmark(1) as RequestFail;

      expect(result.response?.statusCode, status);
      expect(result.serverFail, isNull);
      expect(crashlytics.reports, isEmpty, reason: '$status');
    }
  });

  test('a request says which app sent it', () async {
    final agent = Completer<String?>();
    answer = (request) {
      agent.complete(request.headers.value(HttpHeaders.userAgentHeader));
      request.response.write('{"isBookmarked":true}');
      return request.response.close();
    };
    expect(await api.toggleBookmark(1), isA<RequestSuccess<bool>>());
    expect(await agent.future, api.buildUserAgent());
  });
}
