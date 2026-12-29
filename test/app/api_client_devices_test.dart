import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/auth/login_device.dart';
import 'package:duty_it/app/services/auth/session_end.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _User extends Fake implements User {
  @override
  String get uid => 'A';
  var refreshes = 0;
  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async =>
      forceRefresh ? 'token ${++refreshes}' : 'token';
}

class _Auth extends AuthService {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  AppUser? appUser;
  @override
  var listsDevices = true;
  @override
  Future<void> syncAnalyticsUserId() async {}
}

typedef _Answer = (int status, Object body);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  const phone = LoginDevice(
    key: '7f0b7c1e-6a57-4a0e-9a53-0d1c6f7f2b11',
    name: 'iPhone 16',
    platform: 'IPHONE',
    appVersion: '1.8.0',
  );
  const member = AppUser(id: 1, nickname: '듀잇');
  const signedIn = (
    200,
    {
      'accessToken': 'access',
      'user': {'id': 1},
      'deviceId': 12,
    },
  );
  _Answer failed(int status, String code) => (
    status,
    {'code': code, 'message': code, 'timestamp': '2026-12-28T08:00:00'},
  );
  _Answer refused(String code) => failed(401, code);

  late List<(String path, Object? body, String? bearer)> asked;
  late Map<String, List<_Answer>> answers;
  late _Auth auth;
  late _User user;
  late ApiClient api;

  Future<void> open({
    LoginDevice? device = phone,
    bool background = false,
    bool? asDevice,
  }) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}/api');
    server.listen((request) async {
      final path = '${request.method} ${request.uri.path}';
      final text = await utf8.decoder.bind(request).join();
      Object? body = text;
      try {
        body = jsonDecode(text);
      } on FormatException {
        // The older login sends the bare token.
      }
      asked.add((path, body, request.headers.value('authorization')));
      final left = answers[path] ?? const [];
      final (status, answer) = left.isEmpty
          ? refused('UNAUTHORIZED')
          : left.length > 1
          ? left.removeAt(0)
          : left.first;
      request.response.statusCode = status;
      if (status != HttpStatus.noContent) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(answer));
      }
      await request.response.close();
    });
    api = ApiClient(
      background: background,
      asDevice: asDevice,
      currentFirebaseUser: () => user,
      readDevice: () async => device,
    )..onInit();
    await api.loginAndRefreshToken();
  }

  setUp(() {
    asked = [];
    answers = {
      'POST /api/v1/auth/social': [signedIn],
      'POST /api/v2/auth/social': [signedIn],
    };
    auth = Get.put<AuthService>(_Auth()..appUser = member) as _Auth;
    user = _User();
    addTearDown(Get.reset);
  });

  Iterable<String> paths() => asked.map((request) => request.$1);

  test('signs in as this device', () async {
    await open();
    expect(paths(), ['POST /api/v2/auth/social']);
    expect(asked.single.$3, isNull);
    expect(asked.single.$2, {
      'idToken': 'token',
      'device': {
        'key': phone.key,
        'name': 'iPhone 16',
        'platform': 'IPHONE',
        'appVersion': '1.8.0',
      },
      'opened': true,
    });
    expect(api.isSignedInAsDevice, isTrue);
    expect(auth.appUser?.id, 1);
  });

  test('leaves a server alone that is not known to list devices', () async {
    auth.listsDevices = false;
    await open();
    expect(paths(), ['POST /api/v1/auth/social']);
    expect(asked.single.$2, 'token');
    expect(api.isSignedInAsDevice, isFalse);
  });

  for (final answer in [
    refused('UNAUTHORIZED'),
    failed(404, 'NOT_FOUND'),
    failed(405, 'METHOD_NOT_ALLOWED'),
  ]) {
    test('goes back to the older login when told ${answer.$1}', () async {
      answers['POST /api/v2/auth/social'] = [answer];
      await open();
      expect(paths().last, 'POST /api/v1/auth/social');
      expect(auth.listsDevices, isFalse);
      expect(api.isSignedInAsDevice, isFalse);
      expect(auth.sessionEnd.value, isNull);
      expect(await api.accessToken(), 'access');
    });
  }

  test('signs in without a device the phone cannot tell', () async {
    await open(device: null);
    expect(paths(), ['POST /api/v1/auth/social']);
    // The server is still one that lists them.
    expect(auth.listsDevices, isTrue);
  });

  test('names the device in the background for its own sake, without having '
      'anybody open the app', () async {
    await open(background: true, asDevice: true);
    expect(paths(), ['POST /api/v2/auth/social']);
    final body = asked.single.$2! as Map;
    expect((body['device'] as Map)['key'], phone.key);
    expect(body['opened'], isFalse);
    expect(api.isSignedInAsDevice, isTrue);
  });

  test('says nothing of the device in the background', () async {
    await open(background: true);
    expect(paths(), ['POST /api/v1/auth/social']);
  });

  test('renews an ID token that ran out before giving up', () async {
    answers['POST /api/v2/auth/social'] = [
      refused('LOGIN_EXPIRED'),
      // GetConnect asks again by itself after a 401.
      refused('LOGIN_EXPIRED'),
      signedIn,
    ];
    await open();
    expect(user.refreshes, 1);
    expect((asked.last.$2 as Map)['idToken'], 'token 1');
    expect(api.isSignedInAsDevice, isTrue);
    expect(auth.sessionEnd.value, isNull);
  });

  test('ends a sign-in the server is done with', () async {
    answers['POST /api/v2/auth/social'] = [refused('LOGIN_EXPIRED')];
    await open();
    expect(user.refreshes, 1);
    expect(auth.sessionEnd.value, SessionEnd.expired);
    expect(await api.accessToken(), isNull);
  });

  test('ends the sign-in of a phone signed out elsewhere', () async {
    await open();
    answers['POST /api/v2/auth/social'] = [refused('DEVICE_SIGNED_OUT')];
    answers['GET /api/v1/devices'] = [refused('DEVICE_SIGNED_OUT')];
    expect(await api.getSignedInDevices(), isA<RequestFail>());
    expect(auth.sessionEnd.value, SessionEnd.signedOutElsewhere);
    expect(user.refreshes, 0);
  });

  test('ends the sign-in of a phone the older login turns away', () async {
    auth.listsDevices = false;
    answers['POST /api/v1/auth/social'] = [refused('DEVICE_SIGNED_OUT')];
    await open();
    expect(auth.sessionEnd.value, SessionEnd.signedOutElsewhere);
  });

  test('leaves a new sign-in to the login page', () async {
    auth.appUser = null;
    answers['POST /api/v2/auth/social'] = [refused('DEVICE_SIGNED_OUT')];
    await open();
    expect(auth.sessionEnd.value, isNull);
  });

  test('ends nothing while the server is in trouble', () async {
    answers['POST /api/v2/auth/social'] = [
      (503, {'message': 'down'}),
      signedIn,
    ];
    await open();
    expect(auth.sessionEnd.value, isNull);
    expect(auth.listsDevices, isTrue);
    expect(api.isSignedInAsDevice, isFalse);
    expect(await api.accessToken(), 'access');
    expect(api.isSignedInAsDevice, isTrue);
  });

  test('takes only a whole answer to a sync', () async {
    await open();
    const whole = {
      'cursor': '1.2',
      'reset': false,
      'more': false,
      'changes': <String, dynamic>{},
      'conflicts': <dynamic>[],
      'rejected': <dynamic>[],
    };
    answers['POST /api/v1/sync'] = [
      (200, whole),
      (200, {...whole}..remove('changes')),
      failed(409, 'CONFLICT'),
    ];
    final request = {
      'cursor': null,
      'changes': {
        'dutyDays': [
          {'key': '2026-12-28', 'value': null},
        ],
      },
    };
    expect(await api.syncDuty(request), isA<RequestSuccess>());
    expect(asked.last.$3, 'Bearer access');
    expect(asked.last.$2, request);
    expect(await api.syncDuty(request), isA<RequestFail>());
    expect(await api.syncDuty(request), isA<RequestFail>());
  });

  test('lists the signed-in devices', () async {
    await open();
    answers['GET /api/v1/devices'] = [
      (
        200,
        [
          {
            'id': 12,
            'name': 'iPhone 16',
            'platform': 'IPHONE',
            'appVersion': '1.8.0',
            'openedAt': '2026-12-28T08:10:00',
            'current': true,
            'diaryOpen': true,
          },
          {
            'id': 9,
            'name': 'iPad',
            'platform': 'IPAD',
            'appVersion': null,
            'openedAt': '2026-12-27T23:00:00.123',
            'current': false,
            'diaryOpen': false,
          },
        ],
      ),
    ];
    final result = await api.getSignedInDevices();
    final devices = (result as RequestSuccess<List<SignedInDevice>>).data;
    expect(devices.map((it) => (it.id, it.name, it.isTablet, it.isCurrent)), [
      (12, 'iPhone 16', false, true),
      (9, 'iPad', true, false),
    ]);
    expect(devices.first.openedAt, DateTime.utc(2026, 12, 28, 8, 10));
    expect(devices.map((it) => it.hasDiaryOpen), [true, false]);

    answers['DELETE /api/v1/devices/9'] = [(204, '')];
    expect(await api.signOutDevice(9), isA<RequestSuccess>());
    // Already gone is as good.
    answers['DELETE /api/v1/devices/9'] = [failed(404, 'NOT_FOUND')];
    expect(await api.signOutDevice(9), isA<RequestSuccess>());
  });

  test('reads the holidays', () async {
    await open();
    answers['GET /api/v1/holidays'] = [
      (
        200,
        [
          {'date': '2027-01-01', 'name': '신정'},
          {'date': '2027-02-06', 'name': '설날 연휴'},
        ],
      ),
      (200, {'message': 'a gateway'}),
    ];
    final result = await api.getHolidays();
    expect((result as RequestSuccess<Map<DateTime, String>>).data, {
      DateTime.utc(2027): '신정',
      DateTime.utc(2027, 2, 6): '설날 연휴',
    });
    expect(await api.getHolidays(), isA<RequestFail>());
  });

  group('a phone', () {
    LoginDevice? read(Map<String, Object?> told, TargetPlatform platform) =>
        LoginDevice.fromPhone({'key': phone.key, ...told}, platform);

    test('goes by the name its owner knows', () {
      final iPhone = read({'model': 'iPhone14,2'}, TargetPlatform.iOS)!;
      expect((iPhone.name, iPhone.platform), ('iPhone 13 Pro', 'IPHONE'));
      final newer = read({'model': 'iPhone99,1'}, TargetPlatform.iOS)!;
      expect(newer.name, 'iPhone');
      final iPad = read({
        'model': 'iPad16,3',
        'isTablet': true,
      }, TargetPlatform.iOS)!;
      expect((iPad.name, iPad.platform), ('iPad', 'IPAD'));
      final galaxy = read({'name': 'Galaxy S24'}, TargetPlatform.android)!;
      expect((galaxy.name, galaxy.platform), ('Galaxy S24', 'ANDROID_PHONE'));
      final tablet = read({
        'name': ' ',
        'isTablet': true,
      }, TargetPlatform.android)!;
      expect((tablet.name, tablet.platform), ('Android', 'ANDROID_TABLET'));
    });

    test('without a usable key is not told', () {
      expect(
        LoginDevice.fromPhone({'key': 'short'}, TargetPlatform.iOS),
        isNull,
      );
      expect(LoginDevice.fromPhone({}, TargetPlatform.android), isNull);
    });
  });
}
