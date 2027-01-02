import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/company.dart';
import 'package:duty_it/app/services/auth/signed_in_device.dart';
import 'package:get/get.dart';

import 'fake_friend_server.dart';

/// One phone's line to a [FakeFriendServer], signed in as [me].
class FriendLine extends GetxService implements ApiClient {
  FriendLine(this.server, {this.me});

  final FakeFriendServer server;
  FakePerson? me;

  /// What the server says instead of doing as asked. 0 is no answer at all.
  int? trouble;

  /// The addresses [trouble] is with, as they start. All of them without.
  String? troubledAt;

  /// Holds back the answers until it is completed.
  Completer<void>? holdsBack;

  /// Everything asked for, such as `PATCH /v1/friends {…}`.
  final asked = <String>[];

  Iterable<String> get told => asked.where((line) => !line.startsWith('GET'));

  /// The pages the website has, such as `f`.
  final pages = <String>{};

  /// The website does not answer.
  bool isWebSilent = false;

  Future<bool?> isOnWeb(String url) async =>
      isWebSilent ? null : pages.contains(Uri.parse(url).pathSegments.first);

  /// The hospitals there are, by name with their address.
  final hospitals = <String, String>{};

  @override
  Future<RequestResult<CompanyPage>> searchCompanies({
    String? keyword,
    int page = 0,
    int size = 20,
  }) async {
    asked.add('GET /v1/companies?keyword=$keyword');
    if (trouble case final trouble?) return _fail(trouble, null);
    final found = [
      for (final (id, MapEntry(key: name, value: address))
          in hospitals.entries.indexed)
        if (name.contains(keyword ?? ''))
          Company(id: id + 1, name: name, address: address),
    ];
    return RequestSuccess(
      CompanyPage(
        companies: found.take(size).toList(),
        hasNext: false,
        total: found.length,
      ),
    );
  }

  /// The devices signed in to my account.
  final devices = <SignedInDevice>[];

  @override
  Future<RequestResult<List<SignedInDevice>>> getSignedInDevices() async {
    asked.add('GET /v1/devices');
    final trouble = this.trouble;
    return trouble == null
        ? RequestSuccess([...devices])
        : _fail(trouble, null);
  }

  /// Tells who is signed in from now on.
  final signIns = StreamController<String?>.broadcast(sync: true);

  Future<(int, Object?)> _ask(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
  }) async {
    final uri = query == null
        ? Uri.parse(path)
        : Uri(path: path, queryParameters: query);
    asked.add(
      [method, uri.toString(), if (body != null) jsonEncode(body)].join(' '),
    );
    // Whatever the server does it does with what it knows then.
    await holdsBack?.future;
    if (trouble case final trouble?
        when troubledAt == null || '$method $path'.startsWith(troubledAt!)) {
      return (trouble, null);
    }
    return server.answer(
      me?.id,
      method,
      uri.path,
      query: uri.queryParameters,
      body: body,
    );
  }

  static RequestFail _fail(int status, Object? body) => RequestFail(
    Response(
      statusCode: status,
      // Nobody answered, so there is nothing to read.
      bodyString: status == 0
          ? null
          : jsonEncode(
              body ??
                  {
                    'code': 'ERROR',
                    'message': 'ERROR',
                    'timestamp': '2026-12-28T08:00:00',
                  },
            ),
    ),
  );

  @override
  Future<RequestResult<T>> ask<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    required T Function(Object? answer) read,
  }) async {
    final (status, answer) = await _ask(method, path, body: body, query: query);
    return status >= 200 && status < 300
        ? RequestSuccess(read(answer))
        : _fail(status, answer);
  }

  @override
  Future<RequestResult<bool>> drop(String path) async {
    final (status, answer) = await _ask('DELETE', path);
    return status == 204 || status == 404
        ? RequestSuccess(true)
        : _fail(status, answer);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
