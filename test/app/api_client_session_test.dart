import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _User extends Fake implements User {
  _User(this.uid);
  @override
  final String uid;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => uid;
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
          response.write('{"isBookmarked":true}');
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

    test('for good goes out as a guest\'s', () async {
      await start(403);
      await api.toggleBookmark(7);
      expect(headers, [null]);
      expect(logins, [403]);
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
