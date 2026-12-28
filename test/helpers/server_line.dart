import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'fake_friend_server.dart';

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
  var listsDevices = true;
  @override
  Future<void> syncAnalyticsUserId() async {}
}

T dataOf<T>(RequestResult<T> result) => (result as RequestSuccess<T>).data;
int? statusOf(RequestResult<Object?> result) =>
    (result as RequestFail).response?.statusCode;

/// The app's own client, on a real line to [server] and signed in as
/// [person]. What it asks without an account is added to [strangers].
///
/// The test has to let go of the line it is kept from:
/// `HttpOverrides.global = null`.
Future<ApiClient> dial(
  FakeFriendServer server,
  FakePerson? person,
  List<String> strangers,
) async {
  final line = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => line.close(force: true));
  dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${line.port}/api');
  line.listen((request) async {
    final text = await utf8.decoder.bind(request).join();
    final path = request.uri.path.replaceFirst('/api', '');
    final bearer = request.headers.value('authorization');
    if (bearer == null) strangers.add('${request.method} $path');
    final (status, answer) = path.contains('/auth/')
        ? (
            200,
            {
              'accessToken': 'access',
              'user': {'id': person!.id},
            },
          )
        : server.answer(
            bearer == null ? null : person?.id,
            request.method,
            path,
            query: request.uri.queryParameters,
            body: text.isEmpty ? null : jsonDecode(text),
          );
    request.response.statusCode = status;
    if (answer != null) {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(answer));
    }
    await request.response.close();
  });
  final auth = Get.put<AuthService>(_Auth()) as _Auth;
  if (person != null) auth.appUser = AppUser(id: person.id, nickname: '나');
  final client = ApiClient(
    currentFirebaseUser: () => person == null ? null : _User('${person.id}'),
    readDevice: () async => null,
  )..onInit();
  addTearDown(Get.reset);
  if (person != null) await client.loginAndRefreshToken();
  strangers.clear();
  return client;
}
