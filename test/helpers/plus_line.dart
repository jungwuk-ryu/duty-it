import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:get/get.dart';

import 'duty_account.dart';

/// The line to a server that knows what an account may use, and takes what was
/// bought.
class PlusLine extends GetxService implements ApiClient {
  PlusLine({this.uid = 'A'});

  /// The account that is signed in; null for a guest.
  String? uid;
  final signIns = StreamController<String?>.broadcast();

  static const plansPath = '/v1/plus/plans';
  static const minePath = '/v1/plus';
  static const purchasesPath = '/v1/plus/purchases';

  static const plans = {
    'free': {'itemSlots': 10, 'dailyQuestions': 30},
    'plus': {'itemSlots': 100, 'dailyQuestions': 60},
    'products': [
      {'store': 'APPLE', 'productId': 'duit_plus_monthly'},
      {'store': 'HUAWEI', 'productId': 'duit_plus_monthly'},
    ],
  };
  static const free = {
    'plus': false,
    'itemSlots': 10,
    'dailyQuestions': 30,
    'subscription': null,
  };
  static const paying = {
    'plus': true,
    'itemSlots': 100,
    'dailyQuestions': 60,
    'subscription': {
      'store': 'APPLE',
      'status': 'ACTIVE',
      'autoRenews': true,
      'expiresAt': '2027-01-08T09:30:00',
    },
  };

  /// By path; a number is the status of a failure.
  final answers = <String, Object>{
    plansPath: plans,
    minePath: free,
    purchasesPath: paying,
  };
  final asked = <String>[];

  /// What came with those that sent something.
  final sent = <Map<String, Object?>>[];

  /// What accounts have since they bought something.
  final _bought = <String?, Object?>{};
  Completer<void>? holdsBack;

  @override
  Future<RequestResult<T>> ask<T>(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    required T Function(Object? answer) read,
  }) async {
    asked.add(path);
    if (body is Map<String, Object?>) sent.add(body);
    final account = uid;
    final answer = (path == minePath ? _bought[uid] : null) ?? answers[path];
    await holdsBack?.future;
    if (method != 'GET' && uid != account) return RequestFail(null);
    if (answer is int) return FakeDutyApi.fail(answer);
    if (answer is RequestFail) return answer;
    if (path == purchasesPath) _bought[uid] = answer;
    return RequestSuccess(read(answer));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
