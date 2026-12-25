import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_crashlytics.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'A';

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => null;
}

void main() {
  late FakeCrashlytics crashlytics;
  late HttpServer server;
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
    server.listen((request) => answer(request));
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
  });
  tearDown(() => server.close(force: true));

  ApiClient client({User? user}) =>
      ApiClient(currentFirebaseUser: () => user)..onInit();

  test('a server out of reach says to check the connection', () async {
    final api = client();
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
    final api = client()..httpClient.timeout = const Duration(milliseconds: 50);

    final result = await api.toggleBookmark(1) as RequestFail;

    expect(result.response?.statusCode, 408);
    expect(result.serverFail?.message, '요청 시간이 초과되었습니다.');
  });

  test('what is gone already counts as deleted', () async {
    var status = HttpStatus.notFound;
    answer = (request) {
      request.response.statusCode = status;
      return request.response.close();
    };
    final api = client(user: _User());

    for (final delete in [api.deleteNotification, api.deleteSubscription]) {
      status = HttpStatus.notFound;
      final result = await delete(3);
      expect(result, isA<RequestSuccess<bool>>());
      expect((result as RequestSuccess<bool>).data, isTrue);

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
    final api = client()..httpClient.timeout = const Duration(milliseconds: 50);

    final result = await api
        .toggleBookmark(1)
        .timeout(const Duration(seconds: 5));

    expect((result as RequestFail).response?.statusCode, 408);
  });

  test('a device is not registered without its account, for no reason to '
      'show', () async {
    final result =
        await client(user: _User()).registerDevice('token') as RequestFail;

    expect(result.response, isNull);
    expect(result.serverFail, isNull);
  });

  test('an answer with nothing in it is not reported as broken', () async {
    for (final status in [HttpStatus.notModified, HttpStatus.badGateway]) {
      answer = (request) {
        request.response.statusCode = status;
        return request.response.close();
      };

      final result = await client().toggleBookmark(1) as RequestFail;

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
    final api = client();

    expect(await api.toggleBookmark(1), isA<RequestSuccess<bool>>());
    expect(await agent.future, api.buildUserAgent());
  });
}
