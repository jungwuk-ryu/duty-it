import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/modules/assistant/data/assistant_backend.dart';
import 'package:duty_it/app/modules/assistant/models/assistant_models.dart';
import 'package:get/get.dart';

/// How far the memories have loaded.
enum MemoryLoad { loading, ready, failed }

/// A note for the user about a change, with a way to undo a removal.
class MemoryNotice {
  const MemoryNotice(this.message, {this.undoId, this.done = false});

  final String message;

  /// The notice confirms a change, rather than telling of a problem.
  final bool done;

  /// The memory whose removal can still be undone.
  final int? undoId;
}

/// What the assistant remembers about the signed-in user, and whether it
/// uses it. Every change shows at once and goes back as it was if the
/// server does not take it; a removal waits a moment so that it can be
/// undone.
class AssistantMemoryController extends GetxController {
  AssistantMemoryController({
    required this.backend,
    this.seenAt,
    this.onSeen,
    this.undoWindow = const Duration(milliseconds: 4500),
  });

  /// The longest memory the server keeps, in UTF-16 code units.
  static const maxLength = 300;

  final AssistantBackend backend;

  /// When the user last looked at the memories, for what is new since.
  final Future<DateTime?> Function()? seenAt;

  /// The user has looked at the memories now.
  final void Function()? onSeen;

  /// How long a removal can be undone before it goes to the server.
  final Duration undoWindow;

  final load = MemoryLoad.loading.obs;
  final enabled = true.obs;
  final limit = 40.obs;

  /// The memories, newest first, including ones being removed.
  final items = <AssistantMemory>[].obs;

  /// Memories taken away from the list, while their removal can be undone
  /// or goes to the server.
  final removing = <int>{}.obs;

  /// Remembered since the user last looked.
  final fresh = <int>{}.obs;

  /// The memory being edited.
  final editing = RxnInt();

  /// The memory just changed, and how many changes there have been, so that
  /// the same memory changed twice shows twice.
  final changed = Rxn<(int, int)>();

  /// Every memory is being taken away at once.
  final clearing = false.obs;

  final _notices = StreamController<MemoryNotice>.broadcast();
  Stream<MemoryNotice> get notices => _notices.stream;

  final _undoTimers = <int, Timer>{};
  final _saves = <int, int>{};
  int _changes = 0;
  bool _confirmedEnabled = true;
  bool _toggling = false;
  Future<void>? _loading;

  /// The memories that show.
  List<AssistantMemory> get shown => [
    for (final memory in items)
      if (!removing.contains(memory.id)) memory,
  ];

  bool get full => shown.length >= limit.value;

  @override
  void onClose() {
    // A removal that could still be undone goes now.
    for (final id in _undoTimers.keys.toList()) {
      _undoTimers.remove(id)?.cancel();
      unawaited(_guard(() => backend.deleteMemory(id)));
    }
    unawaited(_notices.close());
    super.onClose();
  }

  void _notify(String message, {int? undoId, bool done = false}) {
    if (!_notices.isClosed) {
      _notices.add(MemoryNotice(message, undoId: undoId, done: done));
    }
  }

  Future<RequestResult<T>> _guard<T>(
    Future<RequestResult<T>> Function() call,
  ) async {
    try {
      return await call();
    } catch (_) {
      return RequestFail(null);
    }
  }

  static bool _missing(RequestResult<Object?> result) =>
      result is RequestFail && result.response?.statusCode == 404;

  static int _newestFirst(AssistantMemory a, AssistantMemory b) {
    final at = a.createdAt, bt = b.createdAt;
    if (at != null && bt != null && at != bt) return bt.compareTo(at);
    return b.id.compareTo(a.id);
  }

  // ---------- Reading ----------

  /// Reads the memories, again when [load] says they could not be read.
  Future<void> reload() =>
      _loading ??= _read().whenComplete(() => _loading = null);

  Future<void> _read() async {
    if (items.isEmpty) load.value = MemoryLoad.loading;
    final (result, seen) = await (
      _guard(backend.memories),
      seenAt?.call().catchError((_) => null) ?? Future.value(),
    ).wait;
    if (isClosed) return;
    switch (result) {
      case RequestSuccess(:final data):
        final list = [...data.items]..sort(_newestFirst);
        final ids = {for (final memory in list) memory.id};
        // A removal still waiting stays waiting, if the memory is still here.
        for (final id in _undoTimers.keys.toList()) {
          if (!ids.contains(id)) _undoTimers.remove(id)?.cancel();
        }
        removing.removeWhere((id) => !ids.contains(id));
        final since = seen ?? DateTime.now().subtract(const Duration(days: 3));
        fresh.assignAll({
          for (final memory in list)
            if (memory.source != 'USER' &&
                (memory.createdAt?.isAfter(since) ?? false))
              memory.id,
        });
        items.assignAll(list);
        enabled.value = data.enabled;
        _confirmedEnabled = data.enabled;
        limit.value = data.limit;
        load.value = MemoryLoad.ready;
        onSeen?.call();
      case RequestFail():
        if (items.isEmpty) {
          load.value = MemoryLoad.failed;
        } else {
          _notify('기억을 새로 불러오지 못했어요');
        }
    }
  }

  // ---------- Using memories ----------

  /// Turns the use of memories on or off. Quick turns go to the server one
  /// after another, ending where the user left it.
  Future<void> setEnabled(bool value) async {
    if (load.value != MemoryLoad.ready || enabled.value == value) return;
    enabled.value = value;
    if (_toggling) return;
    _toggling = true;
    try {
      while (!isClosed && enabled.value != _confirmedEnabled) {
        final target = enabled.value;
        final result = await _guard(() => backend.setMemoryEnabled(target));
        if (isClosed) return;
        if (result is RequestFail) {
          enabled.value = _confirmedEnabled;
          _notify('기억 설정을 바꾸지 못했어요. 다시 시도해 주세요.');
          return;
        }
        _confirmedEnabled = target;
      }
      if (!isClosed) {
        _notify(_confirmedEnabled ? '기억 사용을 켰어요' : '기억 사용을 껐어요', done: true);
      }
    } finally {
      _toggling = false;
    }
  }

  // ---------- Editing ----------

  void startEditing(int id) {
    if (removing.contains(id)) return;
    editing.value = id;
  }

  void stopEditing() => editing.value = null;

  /// The text a memory would be saved as: on one line, as the server keeps
  /// it.
  static String normalize(String text) =>
      text.replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Saves what the memory was changed to. False when there is nothing to
  /// save, and the editing goes on.
  bool save(int id, String text) {
    final content = normalize(text);
    if (content.isEmpty || content.length > maxLength) return false;
    final index = items.indexWhere((memory) => memory.id == id);
    if (index < 0) {
      editing.value = null;
      return true;
    }
    final before = items[index];
    editing.value = null;
    if (content == before.content) return true;
    final edited = before.copyWith(content: content, source: 'USER');
    items[index] = edited;
    fresh.remove(id);
    changed.value = (id, ++_changes);
    final save = (_saves[id] ?? 0) + 1;
    _saves[id] = save;
    unawaited(_sendEdit(id, content, before, edited, save));
    return true;
  }

  Future<void> _sendEdit(
    int id,
    String content,
    AssistantMemory before,
    AssistantMemory edited,
    int save,
  ) async {
    final result = await _guard(
      () => backend.updateMemory(id, content: content),
    );
    // A later edit of the same memory decides what it shows.
    if (isClosed || _saves[id] != save) return;
    _saves.remove(id);
    final index = items.indexWhere((memory) => memory.id == id);
    switch (result) {
      case RequestSuccess(:final data):
        if (index >= 0) items[index] = data;
        _notify('기억을 고쳤어요', done: true);
      case RequestFail() when _missing(result):
        if (index >= 0) items.removeAt(index);
        removing.remove(id);
        _notify('이미 지워진 기억이에요');
      case RequestFail():
        if (index >= 0 && identical(items[index], edited)) {
          items[index] = before;
        }
        _notify('기억을 고치지 못했어요. 다시 시도해 주세요.');
    }
  }

  // ---------- Removing ----------

  /// Takes a memory away; it goes from the server once it can no longer be
  /// undone.
  void remove(int id) {
    if (removing.contains(id) || !items.any((memory) => memory.id == id)) {
      return;
    }
    if (editing.value == id) editing.value = null;
    removing.add(id);
    _undoTimers.remove(id)?.cancel();
    _undoTimers[id] = Timer(undoWindow, () {
      _undoTimers.remove(id);
      unawaited(_sendRemoval(id));
    });
    _notify('기억을 지웠어요', undoId: id, done: true);
  }

  /// Puts back a memory just taken away.
  void undoRemoval(int id) {
    final timer = _undoTimers.remove(id);
    if (timer == null) return;
    timer.cancel();
    removing.remove(id);
  }

  Future<void> _sendRemoval(int id) async {
    final result = await _guard(() => backend.deleteMemory(id));
    if (isClosed) return;
    if (result is RequestSuccess || _missing(result)) {
      items.removeWhere((memory) => memory.id == id);
      fresh.remove(id);
    } else {
      _notify('기억을 지우지 못했어요. 다시 지워 주세요.');
    }
    removing.remove(id);
  }

  /// Takes every memory away; they come back if the server keeps them.
  Future<void> clearAll() async {
    if (clearing.value || items.isEmpty) return;
    clearing.value = true;
    editing.value = null;
    final waiting = _undoTimers.keys.toList();
    for (final id in waiting) {
      _undoTimers.remove(id)?.cancel();
    }
    final ids = {for (final memory in items) memory.id};
    final hiddenBefore = removing.toSet();
    removing.addAll(ids);
    try {
      final result = await _guard(backend.deleteAllMemories);
      if (isClosed) return;
      if (result is RequestSuccess) {
        items.removeWhere((memory) => ids.contains(memory.id));
        removing.removeAll(ids);
        fresh.clear();
        _notify('기억을 모두 지웠어요', done: true);
        return;
      }
      // Back as they were; those taken away one by one before still go.
      removing.removeWhere(
        (id) => ids.contains(id) && !hiddenBefore.contains(id),
      );
      for (final id in waiting) {
        unawaited(_sendRemoval(id));
      }
      _notify('기억을 지우지 못했어요. 다시 시도해 주세요.');
    } finally {
      if (!isClosed) clearing.value = false;
    }
  }
}
