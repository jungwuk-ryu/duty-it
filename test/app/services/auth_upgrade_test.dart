import 'dart:convert';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/box_io.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../helpers/fake_firebase_auth.dart';

// Allow the loopback server in a test that also needs the Flutter binding.
class _Loopback extends HttpOverrides {}

class _RestoredUser extends Fake implements User {
  @override
  String get uid => 'firebase-apple';

  @override
  Future<String?> getIdToken([bool forceRefresh = false]) async => 'id-token';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    '1.6 member stays signed in and recovers preferences after an offline upgrade',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final directory = await Directory.systemTemp.createTemp('auth-upgrade-');
      addTearDown(() => directory.delete(recursive: true));
      final storage = BoxStorage(
        'authService',
        directory: () async => directory,
      );
      // 1.6 wrote AppUser.toJson() directly. It did not record whose profile
      // this was, so its private fields cannot be trusted before sign-in.
      const legacy = {
        'id': 73,
        'email': 'old@example.test',
        'nickname': '이전 이름',
        'autoAddBookmarkToCalendar': true,
        'alarmSettings': {
          'push': true,
          'bookmark': true,
          'calendar': true,
          'marketing': false,
        },
      };
      await File('${directory.path}/authService.gs').writeAsString(
        jsonEncode({'last_used_provider': 'apple', 'app_user': legacy}),
      );
      final box = LocalBox.open(storage);
      expect(await box.initStorage, isTrue);
      final firebase = FakeFirebaseAuth()..currentUser = _RestoredUser();
      addTearDown(firebase.changes.close);
      final identities = <String?>[];
      final service = Get.put(
        AuthService(
          firebaseAuth: firebase,
          storageFactory: (_) => box,
          analyticsUserIdSetter: (id) async => identities.add(id),
        ),
      );
      addTearDown(Get.reset);

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      dotenv.testLoad(fileInput: 'server=http://127.0.0.1:${server.port}');
      var logins = 0;
      final verified = {...legacy, 'nickname': '현재 이름'};
      server.listen((request) async {
        expect(request.uri.path, '/v1/auth/social');
        expect(await utf8.decoder.bind(request).join(), 'id-token');
        request.response.headers.contentType = ContentType.json;
        if (++logins == 1) {
          request.response.statusCode = HttpStatus.serviceUnavailable;
        } else {
          request.response.write(
            jsonEncode({
              'accessToken': 'accepted',
              'tokenType': 'Bearer',
              'isNewUser': false,
              'user': {...verified, 'providerId': firebase.currentUser!.uid},
            }),
          );
        }
        await request.response.close();
      });
      final api = Get.put(
        ApiClient(currentFirebaseUser: () => firebase.currentUser),
      );
      expect(await api.loginAndRefreshToken(), isA<RequestFail>());
      expect(service.isLoggined(), isTrue);
      expect(service.appUser, isNull);
      expect(service.getLastUsedProvider(), SocialProvider.apple);
      expect(identities, [null]);

      expect(
        await api.loginAndRefreshToken(),
        isA<RequestSuccess<LoginResult>>(),
      );
      expect(service.appUser?.toJson(), verified);
      expect(identities, [null, '73']);
      await box.save();
      final persisted = await storage.load();
      expect(persisted['last_used_provider'], 'apple');
      expect(persisted['app_user'], {
        'uid': 'firebase-apple',
        'profile': verified,
      });
    }, _Loopback()),
  );
}
