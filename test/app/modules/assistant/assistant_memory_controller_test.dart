import 'dart:async';
import 'dart:collection';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/controllers/assistant_memory_controller.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Server implements AssistantBackend {
  final reads = Queue<RequestResult<AssistantMemories>>();
  final toggles = <bool>[];
  final toggleResults = Queue<Completer<RequestResult<bool>>>();
  final edits = <(int, String?)>[];
  final editResults = Queue<Completer<RequestResult<AssistantMemory>>>();
  final removed = <int>[];
  RequestResult<bool> removeResult = RequestSuccess(true);
  int cleared = 0;
  RequestResult<bool> clearResult = RequestSuccess(true);

  @override
  Future<RequestResult<AssistantMemories>> memories() async =>
      reads.isEmpty ? RequestFail(null) : reads.removeFirst();

  @override
  Future<RequestResult<bool>> setMemoryEnabled(bool enabled) {
    toggles.add(enabled);
    return toggleResults.isEmpty
        ? Future.value(RequestSuccess(true))
        : toggleResults.removeFirst().future;
  }

  @override
  Future<RequestResult<AssistantMemory>> updateMemory(
    int memoryId, {
    String? category,
    String? content,
  }) {
    edits.add((memoryId, content));
    return editResults.removeFirst().future;
  }

  @override
  Future<RequestResult<bool>> deleteMemory(int memoryId) async {
    removed.add(memoryId);
    return removeResult;
  }

  @override
  Future<RequestResult<bool>> deleteAllMemories() async {
    cleared++;
    return clearResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

AssistantMemory _memory(
  int id, {
  String category = 'PROFILE',
  String source = 'AGENT',
  DateTime? at,
  String? content,
}) => AssistantMemory(
  id: id,
  category: category,
  categoryLabel: MemoryCategory.fromCode(category)?.label ?? '기타',
  content: content ?? '기억 $id',
  source: source,
  createdAt: at ?? DateTime(2026, 12, 1, 9, id),
  updatedAt: at ?? DateTime(2026, 12, 1, 9, id),
);

RequestSuccess<AssistantMemories> _page(
  List<AssistantMemory> items, {
  bool enabled = true,
}) => RequestSuccess(
  AssistantMemories(enabled: enabled, limit: 40, items: items),
);

Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _Server server;
  late AssistantMemoryController memory;
  late List<MemoryNotice> notices;
  DateTime? seen;
  late int seenCalls;

  AssistantMemoryController start({Duration undo = Duration.zero}) {
    final controller = AssistantMemoryController(
      backend: server,
      seenAt: () async => seen,
      onSeen: () => seenCalls++,
      undoWindow: undo,
    );
    controller.onStart();
    controller.notices.listen(notices.add);
    return controller;
  }

  setUp(() {
    Get.testMode = true;
    server = _Server();
    notices = [];
    seen = null;
    seenCalls = 0;
    memory = start(undo: const Duration(hours: 1));
  });

  tearDown(() {
    if (!memory.isClosed) memory.onDelete();
  });

  group('reading', () {
    test(
      'memories come newest first, with those new since the last look',
      () async {
        seen = DateTime(2026, 12, 1, 9, 2, 30);
        server.reads.add(
          _page([
            _memory(1),
            _memory(2),
            _memory(3),
            _memory(4, source: 'USER'),
          ]),
        );
        await memory.reload();

        expect(memory.load.value, MemoryLoad.ready);
        expect(memory.items.map((m) => m.id), [4, 3, 2, 1]);
        // What the user wrote is not news to them.
        expect(memory.fresh, {3});
        expect(seenCalls, 1);
      },
    );

    test('a first look counts the last three days as new', () async {
      server.reads.add(
        _page([
          _memory(1, at: DateTime.now().subtract(const Duration(days: 5))),
          _memory(2, at: DateTime.now().subtract(const Duration(hours: 2))),
        ]),
      );
      await memory.reload();

      expect(memory.fresh, {2});
    });

    test('memories that did not load can load again', () async {
      server.reads.add(RequestFail(null));
      await memory.reload();
      expect(memory.load.value, MemoryLoad.failed);

      server.reads.add(_page([_memory(1)], enabled: false));
      await memory.reload();
      expect(memory.load.value, MemoryLoad.ready);
      expect(memory.enabled.value, isFalse);
      expect(memory.items, hasLength(1));
    });
  });

  group('using memories', () {
    setUp(() async {
      server.reads.add(_page([_memory(1)]));
      await memory.reload();
    });

    test('turning them off goes to the server', () async {
      await memory.setEnabled(false);
      await _settle();

      expect(server.toggles, [false]);
      expect(memory.enabled.value, isFalse);
      expect(notices.last.message, '기억 사용을 껐어요');
      expect(notices.last.done, isTrue);
    });

    test('a turn the server does not take goes back', () async {
      server.toggleResults.add(Completer()..complete(RequestFail(null)));
      await memory.setEnabled(false);
      await _settle();

      expect(memory.enabled.value, isTrue);
      expect(notices.last.message, contains('바꾸지 못했어요'));
      expect(notices.last.done, isFalse);
    });

    test('quick turns end where the user left them', () async {
      final first = Completer<RequestResult<bool>>();
      server.toggleResults.add(first);
      final turning = memory.setEnabled(false);
      await _settle();
      // Turned back on before the server answered.
      await memory.setEnabled(true);
      expect(memory.enabled.value, isTrue);

      first.complete(RequestSuccess(true));
      await turning;
      await _settle();

      expect(server.toggles, [false, true]);
      expect(memory.enabled.value, isTrue);
      expect(notices.single.message, '기억 사용을 켰어요');
    });
  });

  group('removing', () {
    setUp(() async {
      server.reads.add(_page([_memory(1), _memory(2)]));
      await memory.reload();
    });

    test('a removal waits, and can be undone', () async {
      memory.remove(2);
      await _settle();

      expect(memory.shown.map((m) => m.id), [1]);
      expect(notices.last.undoId, 2);

      memory.undoRemoval(2);
      await _settle();

      expect(memory.shown.map((m) => m.id), [2, 1]);
      expect(server.removed, isEmpty);
    });

    test('a removal goes once it can no longer be undone', () async {
      memory.onDelete();
      memory = start();
      server.reads.add(_page([_memory(1), _memory(2)]));
      await memory.reload();

      memory.remove(2);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await _settle();

      expect(server.removed, [2]);
      expect(memory.items.map((m) => m.id), [1]);
      expect(memory.removing, isEmpty);
    });

    test('a removal the server does not take comes back', () async {
      memory.onDelete();
      memory = start();
      server.reads.add(_page([_memory(1), _memory(2)]));
      await memory.reload();
      server.removeResult = RequestFail(null);

      memory.remove(2);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await _settle();

      expect(memory.shown.map((m) => m.id), [2, 1]);
      expect(notices.last.message, contains('지우지 못했어요'));
    });

    test('leaving sends the removals still waiting', () async {
      memory.remove(1);
      memory.onDelete();
      await _settle();

      expect(server.removed, [1]);
    });

    test('clearing takes every memory away', () async {
      memory.remove(1);
      await memory.clearAll();
      await _settle();

      expect(server.cleared, 1);
      expect(memory.items, isEmpty);
      expect(memory.removing, isEmpty);
      // The one taken away before went with the rest.
      expect(server.removed, isEmpty);
      expect(notices.last.message, '기억을 모두 지웠어요');
    });

    test('a clearing the server does not take brings them back', () async {
      server.clearResult = RequestFail(null);
      memory.remove(1);
      await memory.clearAll();
      await _settle();

      expect(memory.shown.map((m) => m.id), [2]);
      // The one taken away before still goes.
      expect(server.removed, [1]);
      expect(notices.last.message, contains('지우지 못했어요'));
    });
  });

  group('editing', () {
    setUp(() async {
      server.reads.add(_page([_memory(1)]));
      await memory.reload();
      memory.startEditing(1);
    });

    test('an edit shows at once, then as the server kept it', () async {
      final answer = Completer<RequestResult<AssistantMemory>>();
      server.editResults.add(answer);

      expect(memory.save(1, '  서울   송파구에 살아요 '), isTrue);

      expect(memory.editing.value, isNull);
      expect(memory.items.single.content, '서울 송파구에 살아요');
      expect(memory.changed.value?.$1, 1);
      expect(server.edits, [(1, '서울 송파구에 살아요')]);

      answer.complete(
        RequestSuccess(_memory(1, source: 'USER', content: '서울 송파구에 살아요')),
      );
      await _settle();

      expect(memory.items.single.source, 'USER');
      expect(notices.last.message, '기억을 고쳤어요');
    });

    test('an edit the server does not take goes back', () async {
      server.editResults.add(Completer()..complete(RequestFail(null)));
      memory.save(1, '바뀐 기억');
      await _settle();

      expect(memory.items.single.content, '기억 1');
      expect(notices.last.message, contains('고치지 못했어요'));
    });

    test('the last of quick edits decides what shows', () async {
      final first = Completer<RequestResult<AssistantMemory>>();
      final second = Completer<RequestResult<AssistantMemory>>();
      server.editResults
        ..add(first)
        ..add(second);
      memory.save(1, '첫 번째');
      memory.save(1, '두 번째');

      second.complete(RequestSuccess(_memory(1, content: '두 번째')));
      await _settle();
      first.complete(RequestSuccess(_memory(1, content: '첫 번째')));
      await _settle();

      expect(memory.items.single.content, '두 번째');
    });

    test('a blank edit is not saved, and an unchanged one sends nothing', () {
      expect(memory.save(1, '   '), isFalse);
      expect(memory.editing.value, 1);

      expect(memory.save(1, ' 기억 1 '), isTrue);
      expect(memory.editing.value, isNull);
      expect(server.edits, isEmpty);
    });
  });
}
