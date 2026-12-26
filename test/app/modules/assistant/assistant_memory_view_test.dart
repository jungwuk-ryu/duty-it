import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:duty_it/app/modules/assistant/views/assistant_memory_view.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/assistant_service.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/shown_text.dart';

class _Server implements AssistantBackend {
  final reads = Queue<RequestResult<AssistantMemories>>();
  final toggles = <bool>[];
  final edits = <(int, String?)>[];
  final removed = <int>[];
  int cleared = 0;

  @override
  Future<RequestResult<AssistantStatus>> status({
    String? screen,
    String? ref,
  }) async => RequestSuccess(
    const AssistantStatus(
      available: true,
      quota: AssistantQuota(limit: 30, used: 6, remaining: 24),
    ),
  );

  @override
  Future<RequestResult<AssistantMemories>> memories() async =>
      reads.isEmpty ? RequestFail(null) : reads.removeFirst();

  @override
  Future<RequestResult<bool>> setMemoryEnabled(bool enabled) async {
    toggles.add(enabled);
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<AssistantMemory>> updateMemory(
    int memoryId, {
    String? category,
    String? content,
  }) async {
    edits.add((memoryId, content));
    return RequestSuccess(_memory(memoryId, content: content, source: 'USER'));
  }

  @override
  Future<RequestResult<bool>> deleteMemory(int memoryId) async {
    removed.add(memoryId);
    return RequestSuccess(true);
  }

  @override
  Future<RequestResult<bool>> deleteAllMemories() async {
    cleared++;
    return RequestSuccess(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

AssistantMemory _memory(
  int id, {
  String category = 'PROFILE',
  String source = 'AGENT',
  String? content,
}) {
  // The view labels these memories as today, even during the first hour.
  final at = DateTime.now();
  return AssistantMemory(
    id: id,
    category: category,
    categoryLabel: MemoryCategory.fromCode(category)!.label,
    content: content ?? '기억 $id',
    source: source,
    createdAt: at,
    updatedAt: at,
  );
}

RequestSuccess<AssistantMemories> _page(List<AssistantMemory> items) =>
    RequestSuccess(AssistantMemories(enabled: true, limit: 40, items: items));

void main() {
  late _Server server;

  setUp(() {
    Get.testMode = true;
    server = _Server();
  });

  tearDown(() async {
    await Get.delete<AssistantService>(force: true);
    Get.reset();
  });

  Future<void> wait(WidgetTester tester, [int frames = 10]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  void signIn(
    WidgetTester tester, {
    String? Function()? currentUid,
    Stream<String?> authChanges = const Stream.empty(),
  }) {
    tester.view
      ..physicalSize = const Size(1290, 5400)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    Get.put(
      AssistantService(
        currentUid: currentUid ?? () => 'nurse',
        authChanges: authChanges,
        backend: server,
        applyEffect: (_) {},
        openLogin: () async {},
        openChat: (_) async {},
      ),
      permanent: true,
    );
  }

  Future<void> open(WidgetTester tester, {ThemeData? theme}) async {
    signIn(tester);
    await tester.pumpWidget(
      GetMaterialApp(theme: theme, home: const AssistantMemoryView()),
    );
    await wait(tester);
  }

  testWidgets('memories show by what they are about', (tester) async {
    server.reads.add(
      _page([
        _memory(1, content: '서울 송파구에 살아요'),
        _memory(2, content: '신규 간호사예요', source: 'USER'),
        _memory(3, category: 'GOAL', content: '내년 2월 국시 합격'),
      ]),
    );
    await open(tester);

    expect(findText('나에 대해'), findsOneWidget);
    expect(findText('목표'), findsOneWidget);
    expect(
      findTextContaining('서울 송파구에 살아요', findRichText: true),
      findsOneWidget,
    );
    expect(
      findTextContaining('내년 2월 국시 합격', findRichText: true),
      findsOneWidget,
    );
    // Only what the assistant remembered on its own is news.
    expect(findText('새로'), findsNWidgets(2));
    expect(findText('오늘 · 대화에서 기억함'), findsNWidgets(2));
    expect(findText('오늘 · 직접 남김'), findsOneWidget);
    expect(findText('오늘 남은 질문'), findsOneWidget);
    expect(findText('기억 모두 지우기'), findsOneWidget);
  });

  testWidgets('a memory kept in a newer way is not said to be the user\'s', (
    tester,
  ) async {
    server.reads.add(_page([_memory(1, content: '가져온 메모', source: 'IMPORT')]));
    await open(tester);
    expect(findText('오늘'), findsOneWidget);
    expect(findTextContaining('직접'), findsNothing);
  });

  testWidgets('with nothing remembered, it says so', (tester) async {
    server.reads.add(_page([]));
    await open(tester);

    expect(findText('아직 기억한 게 없어요'), findsOneWidget);
    expect(findText('기억 모두 지우기'), findsNothing);
  });

  testWidgets('that nothing is remembered is said on a card as wide as the '
      "page's others", (tester) async {
    // The font for tests is so wide that the words alone fill the page.
    await (FontLoader(
      FontFamily.pretendard,
    )..addFont(rootBundle.load(Assets.fonts.pretendardRegular))).load();
    server.reads.add(_page([]));
    await open(tester, theme: AppTheme.light);

    double cardOf(String text) => tester
        .getSize(
          find.ancestor(
            of: findText(text),
            matching: find.byType(SettingsCard),
          ),
        )
        .width;
    expect(cardOf('아직 기억한 게 없어요'), cardOf('기억 사용'));
  });

  testWidgets('memories that did not load can load again', (tester) async {
    server.reads
      ..add(RequestFail(null))
      ..add(_page([_memory(1, content: '서울 송파구에 살아요')]));
    await open(tester);

    expect(findText('기억을 불러오지 못했어요'), findsOneWidget);

    await tester.tap(findText('다시 불러오기'));
    await wait(tester);

    expect(
      findTextContaining('서울 송파구에 살아요', findRichText: true),
      findsOneWidget,
    );
    expect(findText('기억을 불러오지 못했어요'), findsNothing);
  });

  testWidgets('a memory taken away can be put back', (tester) async {
    server.reads.add(_page([_memory(1, content: '서울 송파구에 살아요')]));
    await open(tester);

    await tester.tap(find.byTooltip('지우기'));
    await wait(tester, 3);

    expect(findText('기억을 지웠어요'), findsOneWidget);
    await tester.tap(findText('되돌리기'));
    await wait(tester, 3);

    expect(
      findTextContaining('서울 송파구에 살아요', findRichText: true),
      findsOneWidget,
    );
    expect(findText('아직 기억한 게 없어요'), findsNothing);
    await wait(tester, 30);
    expect(server.removed, isEmpty);
  });

  testWidgets('a memory is changed where it is', (tester) async {
    server.reads.add(_page([_memory(1, content: '서울 송파구에 살아요')]));
    await open(tester);

    await tester.tap(find.byTooltip('고치기'));
    await wait(tester, 2);
    expect(find.byType(TextField), findsOneWidget);
    // Ready to be added to, where it ends.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(
      field.controller!.selection,
      const TextSelection.collapsed(offset: '서울 송파구에 살아요'.length),
    );

    await tester.enterText(find.byType(TextField), '서울 강동구에 살아요');
    await tester.tap(findText('저장'));
    await wait(tester, 3);

    expect(find.byType(TextField), findsNothing);
    expect(findText('서울 강동구에 살아요', findRichText: true), findsOneWidget);
    expect(server.edits, [(1, '서울 강동구에 살아요')]);
  });

  testWidgets("the buttons of a memory being changed are in the app's font", (
    tester,
  ) async {
    server.reads.add(_page([_memory(1)]));
    await open(tester, theme: AppTheme.light);

    await tester.tap(find.byTooltip('고치기'));
    await wait(tester, 2);

    for (final button in ['취소', '저장']) {
      expect(fontOf(tester, find.text(button)), FontFamily.pretendard);
    }
  });

  testWidgets('every memory goes, after asking', (tester) async {
    server.reads.add(_page([_memory(1), _memory(2, category: 'GOAL')]));
    await open(tester);

    await tester.tap(findText('기억 모두 지우기'));
    await wait(tester, 3);
    expect(findText('기억을 모두 지울까요?'), findsOneWidget);

    await tester.tap(findText('모두 지우기'));
    await wait(tester);

    expect(server.cleared, 1);
    expect(findText('아직 기억한 게 없어요'), findsOneWidget);
  });

  testWidgets('the button that takes them all away grows with larger text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 3.12;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    server.reads.add(_page([_memory(1)]));
    await open(tester);
    await tester.scrollUntilVisible(find.text('기억 모두 지우기'), 200);

    expect(drawnWhole(tester, find.text('기억 모두 지우기')), isTrue);
  });

  testWidgets('closes when another account comes, with what it asks', (
    tester,
  ) async {
    String? uid = 'nurse';
    final changes = StreamController<String?>.broadcast();
    addTearDown(changes.close);
    server.reads.add(_page([_memory(1, content: '서울 송파구에 살아요')]));
    signIn(tester, currentUid: () => uid, authChanges: changes.stream);
    await tester.pumpWidget(const GetMaterialApp(home: Text('대화')));
    unawaited(Get.to<void>(() => const AssistantMemoryView()));
    await wait(tester);
    expect(findText('서울 송파구에 살아요'), findsOneWidget);
    await tester.tap(findText('기억 모두 지우기'));
    await wait(tester);
    expect(findText('기억을 모두 지울까요?'), findsOneWidget);

    uid = 'doctor';
    changes.add(uid);
    await wait(tester);

    expect(findText('기억을 모두 지울까요?'), findsNothing);
    expect(find.byType(AssistantMemoryView), findsNothing);
    expect(find.text('대화'), findsOneWidget);
    expect(server.cleared, 0);
  });

  testWidgets('with memories off, a note says they are not used', (
    tester,
  ) async {
    server.reads.add(_page([_memory(1)]));
    await open(tester);

    await tester.tap(findText('기억 사용'));
    await wait(tester, 4);

    expect(server.toggles, [false]);
    expect(findTextContaining('지금은 기억을 답에 쓰지 않아요'), findsOneWidget);
  });

  testWidgets('with memories off and none kept, the note says so', (
    tester,
  ) async {
    server.reads.add(
      RequestSuccess(
        const AssistantMemories(enabled: false, limit: 40, items: []),
      ),
    );
    await open(tester);

    expect(findTextContaining('지금은 새로 기억하지 않아요'), findsOneWidget);
    expect(findTextContaining('아래 기억을'), findsNothing);
  });
}
