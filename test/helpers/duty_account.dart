import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/app_user.dart';
import 'package:duty_it/app/modules/login/models/login_result.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:get/get.dart';

import 'fake_duty_server.dart';

/// The server as one phone reaches it, with the rosters of [accounts].
class FakeDutyApi extends GetxService implements ApiClient {
  FakeDutyApi({required this.now, this.deviceId = 1});

  final DateTime Function() now;
  final int deviceId;
  final accounts = <String, FakeDutyServer>{};
  String? uid = 'A';

  FakeDutyServer get account => accounts[uid!] ??= FakeDutyServer();

  /// What the server says instead of doing as asked.
  RequestFail? trouble;

  /// Holds back the answers until it is completed.
  Completer<void>? holdsBack;
  final requests = <Map<String, dynamic>>[];

  @override
  bool isSignedInAsDevice = true;

  /// Whether signing in again gives this phone a name.
  bool knowsDevices = true;
  int logins = 0;

  List<SignedInDevice> devices = [];
  final signedOut = <int>[];

  static RequestFail fail(int status, [String code = 'ERROR']) => RequestFail(
    Response(
      statusCode: status,
      bodyString: jsonEncode({
        'code': code,
        'message': code,
        'timestamp': '2026-12-28T08:00:00',
      }),
    ),
  );

  @override
  Future<RequestResult<Map<String, dynamic>>> syncDuty(
    Map<String, dynamic> request,
  ) async {
    requests.add(request);
    final account = uid == null ? null : this.account;
    await holdsBack?.future;
    if (trouble case final trouble?) return trouble;
    return RequestSuccess(
      account!.sync(deviceId, request, now: now().millisecondsSinceEpoch),
    );
  }

  @override
  Future<RequestResult<LoginResult>> loginAndRefreshToken() async {
    logins++;
    if (trouble case final trouble?) return trouble;
    isSignedInAsDevice = knowsDevices;
    return RequestSuccess(
      const LoginResult(
        accessToken: 'token',
        user: AppUser(id: 1, nickname: '듀잇'),
      ),
    );
  }

  @override
  Future<RequestResult<List<SignedInDevice>>> getSignedInDevices() async =>
      trouble ?? RequestSuccess([...devices]);

  @override
  Future<RequestResult<bool>> signOutDevice(int id) async {
    if (trouble case final trouble?) return trouble;
    signedOut.add(id);
    devices.removeWhere((device) => device.id == id);
    return RequestSuccess(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
