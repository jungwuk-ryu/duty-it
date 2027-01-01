import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Server implements AssistantBackend {
  bool? dutyAccess = false;
  Completer<RequestResult<bool>>? changing;

  /// Holds back what the server says of itself.
  Completer<void>? holdsBack;

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async {
    final says = AssistantStatus(available: true, dutyAccess: dutyAccess);
    await holdsBack?.future;
    return RequestSuccess(says);
  }

  @override
  Future<RequestResult<bool>> setDutyAccess(bool allowed) =>
      (changing = Completer()).future;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Server server;
  late AssistantService service;
  String? uid;

  bool? access() => service.status.value?.dutyAccess;

  setUp(() async {
    uid = 'nurse';
    server = _Server();
    service = Get.put(
      AssistantService(
        currentUid: () => uid,
        authChanges: const Stream.empty(),
        backend: server,
        applyEffect: (_) {},
        openLogin: () async {},
        openChat: (_) async {},
      ),
    );
    await pumpEventQueue();
  });

  tearDown(Get.reset);

  test('lets the roster be read at once, and tells the server', () async {
    expect(access(), isFalse);
    final done = service.setDutyAccess(true);
    expect(access(), isTrue);
    server.changing!.complete(RequestSuccess(true));
    expect(await done, isTrue);
    expect(access(), isTrue);
  });

  test('is as it was when the server does not take it', () async {
    final done = service.setDutyAccess(true);
    server.changing!.complete(RequestFail(null));
    expect(await done, isFalse);
    expect(access(), isFalse);
  });

  test('goes by the user, not by what the server said before', () async {
    server.holdsBack = Completer();
    final reading = service.refreshStatus(force: true);
    final done = service.setDutyAccess(true);
    server.changing!.complete(RequestSuccess(true));
    await done;
    server.holdsBack!.complete();
    await reading;
    expect(access(), isTrue);

    // What it says afterwards counts again.
    server
      ..holdsBack = null
      ..dutyAccess = false;
    await service.refreshStatus(force: true);
    expect(access(), isFalse);
  });

  test('keeps out of the next account', () async {
    final done = service.setDutyAccess(true);
    uid = 'other';
    server.changing!.complete(RequestSuccess(true));
    expect(await done, isFalse);
  });

  test('changes nothing a server does not know of', () async {
    server.dutyAccess = null;
    await service.refreshStatus(force: true);
    expect(await service.setDutyAccess(true), isFalse);
    expect(server.changing, isNull);
    expect(access(), isNull);
  });
}
