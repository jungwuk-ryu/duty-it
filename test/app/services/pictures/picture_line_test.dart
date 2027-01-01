import 'dart:io';
import 'dart:typed_data';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/services/duty/duty_sync_engine.dart';
import 'package:duty_it/app/services/pictures/picture_line.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _Api extends GetxService implements ApiClient {
  /// One after the other; the last one stays.
  List<String?> tokens = ['fresh'];
  final refreshes = <bool>[];
  bool isAway = false;

  @override
  String get serverBaseUrl => 'https://example.test/api';

  @override
  String buildUserAgent() => 'DutyIt/1.7';

  @override
  Future<String?> accessToken({bool refresh = false}) async {
    refreshes.add(refresh);
    if (isAway) throw const TokenUnavailableException(503);
    return tokens.length > 1 ? tokens.removeAt(0) : tokens.single;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _file = Uint8List.fromList([0, 200, 255, 10, 13, 128]);

void main() {
  late _Api api;
  late List<http.Request> requests;
  String? account = 'A';

  PictureLine line(
    Future<http.Response> Function(http.Request request) answer,
  ) => PictureLine(
    api: api,
    currentUid: () => account,
    open: () => MockClient((request) {
      requests.add(request);
      return answer(request);
    }),
  );

  setUp(() {
    api = _Api();
    requests = [];
    account = 'A';
  });

  test('sends the bytes as they are', () async {
    final sent = await line((_) async => http.Response('', 204))
        .send('abc', _file);
    expect(sent, isNull);
    final request = requests.single;
    expect(request.method, 'PUT');
    expect('${request.url}', 'https://example.test/api/v1/my-images/abc');
    expect(request.headers['content-type'], 'image/webp');
    expect(request.headers['authorization'], 'Bearer fresh');
    expect(request.headers['user-agent'], 'DutyIt/1.7');
    expect(request.bodyBytes, _file);
  });

  test('gets the bytes as they are', () async {
    final answer = await line((_) async => http.Response.bytes(_file, 200))
        .fetch('abc');
    expect(answer.file, _file);
    expect(answer.failure, isNull);
    expect(requests.single.method, 'GET');
    expect(requests.single.headers.containsKey('content-type'), isFalse);
  });

  test('signs in again where the token has run out, once', () async {
    api.tokens = ['old', 'fresh'];
    final sent = await line(
      (request) async => http.Response(
        '',
        request.headers['authorization'] == 'Bearer fresh' ? 204 : 401,
      ),
    ).send('abc', _file);
    expect(sent, isNull);
    expect(api.refreshes, [false, true]);

    requests.clear();
    final refused = await line((_) async => http.Response('', 401))
        .send('abc', _file);
    expect(refused, DutySyncFailure.refused);
    expect(requests, hasLength(2));
  });

  test('tells what stands in the way', () async {
    for (final (status, failure) in const [
      (404, DutySyncFailure.notOffered),
      (405, DutySyncFailure.notOffered),
      (400, DutySyncFailure.refused),
      (413, DutySyncFailure.refused),
      // As many as an account may keep.
      (429, DutySyncFailure.refused),
      (408, DutySyncFailure.unreachable),
      (503, DutySyncFailure.unreachable),
    ]) {
      final sent = await line((_) async => http.Response('', status))
          .send('abc', _file);
      expect(sent, failure, reason: '$status');
    }
    for (final (status, failure) in const [
      (404, null),
      (429, DutySyncFailure.unreachable),
      (500, DutySyncFailure.unreachable),
    ]) {
      final answer = await line((_) async => http.Response('', status))
          .fetch('abc');
      expect(answer.file, isNull);
      expect(answer.failure, failure, reason: '$status');
    }
  });

  test('is unreachable without a connection or a token', () async {
    final lost = line((_) async => throw const SocketException('gone'));
    expect(await lost.send('abc', _file), DutySyncFailure.unreachable);
    api.isAway = true;
    expect((await lost.fetch('abc')).failure, DutySyncFailure.unreachable);
  });

  test('is for the account that asked and no other', () async {
    api.tokens = [null];
    final guest = line((_) async => http.Response('', 204));
    expect(await guest.send('abc', _file), DutySyncFailure.signedOut);
    expect(requests, isEmpty);

    api.tokens = ['fresh'];
    final changed = line((_) async {
      account = 'B';
      return http.Response.bytes(_file, 200);
    });
    final answer = await changed.fetch('abc');
    expect(answer.file, isNull);
    expect(answer.failure, DutySyncFailure.signedOut);
  });
}
