import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_stream_event.dart';
import 'package:duty_it/app/modules/assistant/views/assistant_view.dart';
import 'package:duty_it/app/modules/assistant/widgets/turn_cards.dart';
import 'package:duty_it/app/modules/plus/widgets/plus_sheet.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_space.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/plus_line.dart';
import '../../../helpers/plus_shop.dart';
import '../../../helpers/shown_text.dart';

/// A server with room for so many questions a day.
class _Server implements AssistantBackend {
  final asked = <String>[];
  int limit = 30;
  int used = 30;

  /// How many are left, where that is not what the numbers say.
  int? left;

  /// Keeps it from saying how many there are left.
  Completer<void>? holdsBack;

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async {
    await holdsBack?.future;
    return RequestSuccess(
      AssistantStatus(
        available: true,
        quota: AssistantQuota(
          limit: limit,
          used: used,
          remaining: left ?? limit - used,
        ),
      ),
    );
  }

  @override
  Future<RequestResult<AssistantHistoryPage>> history({
    int? before,
    int size = 20,
  }) async =>
      RequestSuccess(const AssistantHistoryPage(items: [], hasMore: false));

  @override
  Stream<AssistantStreamEvent> ask({
    required String clientMessageId,
    required String text,
    String? screen,
    String? ref,
  }) {
    asked.add(text);
    return used < limit
        // It thinks.
        ? StreamController<AssistantStreamEvent>().stream
        : Stream.value(
            const ErrorEvent(
              code: 'ASSISTANT_DAILY_LIMIT',
              message: '오늘 질문을 모두 썼어요.',
            ),
          );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

const _question = '수액 속도 계산해줘';

void main() {
  late _Server server;
  late DutySpaceFixture duty;
  late FakePlusShop shop;
  late PlusLine line;

  setUp(() {
    LocalBox.storageFactory = (_) => MemoryStorage();
    server = _Server();
    shop = FakePlusShop();
    line = PlusLine();
  });

  tearDown(() async {
    await Get.delete<AssistantService>(force: true);
    closeDutySpace();
  });

  Future<void> rest(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  AssistantService assistant() => Get.find<AssistantService>();

  /// The chat after a question the day had no room for, of which the phone
  /// has heard of [known].
  Future<void> open(
    WidgetTester tester, {
    bool sells = true,
    int? known,
    bool isSilent = false,
  }) async {
    final used = server.used;
    server.used = known ?? used;
    duty = await DutySpaceFixture.open(plus: line, shop: sells ? shop : null);
    Get.put(
      AssistantService(
        currentUid: () => 'A',
        authChanges: const Stream.empty(),
        backend: server,
        applyEffect: (_) {},
        openLogin: () async {},
        openChat: (_) async {},
      ),
      permanent: true,
    );
    await pumpDutyPage(
      tester,
      const AssistantView(),
      size: const Size(390, 1400),
      settles: false,
    );
    await rest(tester);
    server.used = used;
    if (isSilent) server.holdsBack = Completer();
    await tester.enterText(find.byType(TextField), _question);
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('보내기'));
    await rest(tester);
    expect(server.asked, [_question]);
  }

  Future<void> close(WidgetTester tester, {bool sells = true}) async {
    if (sells) duty.purchases.onClose();
    await tester.pumpWidget(const SizedBox());
  }

  final card = find.byType(DailyLimitCard);
  Finder inCard(Finder target) => find.descendant(of: card, matching: target);
  final field = find.byType(TextField);

  testWidgets('says how to have more, beside a way that costs nothing', (
    tester,
  ) async {
    await open(tester);
    expect(inCard(findText('오늘 질문을 모두 썼어요')), findsOneWidget);
    expect(inCard(find.text('30 / 30 · 자정에 다시 채워져요')), findsOneWidget);
    expect(
      inCard(
        findText(
          '북마크와 캘린더는 지금도 그대로 쓸 수 있어요. '
          '듀잇 플러스면 하루 60번까지 물어볼 수 있어요.',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('내일 물어볼게요'));
    await rest(tester);
    expect(card, findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, _question);
    expect(findText('질문은 입력칸에 적어 뒀어요'), findsOneWidget);
    expect(server.asked, hasLength(1));
    await close(tester);
  });

  testWidgets('the question is answered as soon as there is more', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('듀잇 플러스 보기 · 월 2,200원'));
    await rest(tester);
    expect(find.byType(PlusSheet), findsOneWidget);
    server.limit = 60;
    await tester.tap(find.text('월 2,200원으로 시작하기'));
    await rest(tester);
    expect(find.byType(PlusSheet), findsNothing);
    expect(findText('듀잇 플러스를 시작했어요. 하루 60번 물어봐요'), findsOneWidget);
    expect(server.asked, [_question, _question]);
    expect(card, findsNothing);
    expect(findText(_question), findsOneWidget);
    await close(tester);
  });

  testWidgets('whoever only looked is still where they were', (tester) async {
    await open(tester);
    await tester.tap(find.text('듀잇 플러스 보기 · 월 2,200원'));
    await rest(tester);
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await rest(tester);
    expect(card, findsOneWidget);
    expect(server.asked, hasLength(1));
    await close(tester);
  });

  testWidgets('speaks of nothing that cannot be had', (tester) async {
    await open(tester, sells: false);
    expect(inCard(findText('북마크와 캘린더는 지금도 그대로 쓸 수 있어요.')), findsOneWidget);
    expect(findTextContaining('플러스'), findsNothing);
    expect(find.text('북마크 보기'), findsOneWidget);
    expect(find.text('캘린더 보기'), findsOneWidget);
    await close(tester, sells: false);
  });

  testWidgets('whoever has it is not offered it', (tester) async {
    line.answers[PlusLine.minePath] = PlusLine.paying;
    server
      ..limit = 60
      ..used = 60;
    await open(tester);
    expect(inCard(find.text('60 / 60 · 자정에 다시 채워져요')), findsOneWidget);
    expect(findTextContaining('플러스'), findsNothing);
    expect(find.text('북마크 보기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nor is anybody where it would bring no more', (tester) async {
    server
      ..limit = 60
      ..used = 60;
    await open(tester);
    expect(findTextContaining('플러스'), findsNothing);
    expect(find.text('북마크 보기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('what was paid for is not offered again', (tester) async {
    line.answers[PlusLine.purchasesPath] = 503;
    await open(tester);
    await tester.tap(find.text('듀잇 플러스 보기 · 월 2,200원'));
    await rest(tester);
    await tester.tap(find.text('월 2,200원으로 시작하기'));
    await rest(tester);
    expect(findText('결제는 됐어요'), findsOneWidget);
    Navigator.of(tester.element(find.byType(PlusSheet))).pop();
    await rest(tester);
    expect(inCard(findText('오늘 질문을 모두 썼어요')), findsOneWidget);
    expect(findTextContaining('플러스'), findsNothing);
    expect(find.text('북마크 보기'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a day can be used up before its number', (tester) async {
    server
      ..used = 30
      ..left = 0;
    await open(tester);
    server.used = 12;
    unawaited(assistant().refreshStatus(force: true));
    await rest(tester);
    expect(inCard(find.text('30 / 30 · 자정에 다시 채워져요')), findsOneWidget);
    await close(tester);
  });

  testWidgets('believes the server that the day is used up', (tester) async {
    // Many were asked on another phone since this one last heard, and it
    // does not hear of them now.
    await open(tester, known: 12, isSilent: true);
    expect(inCard(findText('오늘 질문을 모두 썼어요')), findsOneWidget);
    await close(tester);
  });

  testWidgets('the next day it can be asked again', (tester) async {
    await open(tester);
    server.used = 0;
    unawaited(assistant().refreshStatus(force: true));
    await rest(tester);
    expect(inCard(findText('다시 물어볼 수 있어요')), findsOneWidget);
    expect(inCard(find.text('0 / 30 · 오늘 30번 남았어요')), findsOneWidget);
    expect(findTextContaining('플러스'), findsNothing);
    await tester.tap(find.text('다시 물어보기'));
    await rest(tester);
    expect(server.asked, [_question, _question]);
    expect(card, findsNothing);
    await close(tester);
  });
}
