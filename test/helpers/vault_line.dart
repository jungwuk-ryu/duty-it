import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:duty_it/app/services/pictures/file_line.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;

import 'fake_diary_server.dart';

/// What happens to a request on its way.
enum Travel { arrives, losesRequest, losesAnswer }

/// One phone's line to the accounts' locked diaries.
class VaultLine extends GetxService implements ApiClient {
  VaultLine(this.server, {this.device = 1, this.uid = 'A'});

  /// The diary of the account that is signed in.
  FakeDiaryServer server;
  final int device;
  String? uid;

  /// How the next requests travel.
  Travel Function() travel = () => Travel.arrives;

  /// What somebody does while there is no answer yet.
  void Function()? whileWaiting;

  /// Holds back the answers until it is completed.
  Completer<void>? holdsBack;

  /// What the server says instead of doing as asked.
  (int, String)? trouble;

  /// Everything asked for, such as `GET /v1/diary/vault`.
  final asked = <String>[];

  /// What was sent to `/v1/diary/sync`.
  final requests = <Map<String, dynamic>>[];
  final signIns = StreamController<String?>.broadcast(sync: true);

  @override
  bool isSignedInAsDevice = true;

  /// Whether signing in again gives this phone a name.
  bool knowsDevices = true;

  /// Whether the server is new enough to keep diaries.
  bool keepsDiaries = true;

  /// What the devices are called that are signed in to the account.
  Map<int, String> names = const {};

  late final FileLine files = _Files(this);

  Future<DiaryServerAnswer> _ask(
    String method,
    String address,
    Object? body,
  ) async {
    final url = Uri.parse(address);
    asked.add('$method ${url.path}');
    final how = travel();
    final server = this.server;
    final answer = how == Travel.losesRequest
        ? null
        : switch (trouble) {
            (final status, final code) => (
              status,
              {
                'code': code,
                'message': code,
                'timestamp': '2026-12-28T08:00:00',
              },
            ),
            // It is not the diary that is asked for.
            null when url.path == '/v1/devices' => (200, null),
            null => server.answer(
              device,
              method,
              url.path,
              query: url.queryParameters,
              body: body is Uint8List ? body : jsonDecode(jsonEncode(body)),
            ),
          };
    await holdsBack?.future;
    whileWaiting?.call();
    return how == Travel.arrives ? answer! : (0, null);
  }

  @override
  Future<RequestResult<T>> ask<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    required T Function(Object? answer) read,
  }) async {
    if (path.endsWith('/sync')) requests.add(body! as Map<String, dynamic>);
    final (status, answer) = await _ask(method, path, body);
    return status >= 200 && status < 300
        ? RequestSuccess(
            read(answer == null ? null : jsonDecode(jsonEncode(answer))),
          )
        : RequestFail(
            Response(
              statusCode: status,
              bodyString: answer == null ? null : jsonEncode(answer),
            ),
          );
  }

  @override
  Future<RequestResult<List<SignedInDevice>>> getSignedInDevices() async => ask(
    'GET',
    '/v1/devices',
    read: (_) => [
      for (final MapEntry(key: id, value: name) in names.entries)
        SignedInDevice(
          id: id,
          name: name,
          isTablet: name.contains('iPad'),
          isCurrent: id == device,
          openedAt: DateTime.utc(2026, 12, 17),
          hasDiaryOpen: server.vault != null && server.isOpenOn(id),
        ),
    ],
  );

  @override
  Future<RequestResult<LoginResult>> loginAndRefreshToken() async {
    asked.add('login');
    isSignedInAsDevice = knowsDevices;
    return RequestSuccess(
      const LoginResult(
        accessToken: 'token',
        user: AppUser(id: 1, nickname: '듀잇'),
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Files implements FileLine {
  _Files(this._line);

  final VaultLine _line;

  @override
  String? get account => _line.uid;

  @override
  Future<({http.Response? answer, bool isSignedOut})> ask(
    String method,
    String path, {
    Uint8List? file,
    String? type,
  }) async {
    if (account == null) return (answer: null, isSignedOut: true);
    final (status, body) = await _line._ask(method, path, file);
    return (
      answer: status == 0
          ? null
          : http.Response.bytes(
              body is Uint8List ? body : utf8.encode(jsonEncode(body)),
              status,
            ),
      isSignedOut: false,
    );
  }
}
