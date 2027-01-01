import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';
import 'package:synchronized/synchronized.dart';

/// Keeps one of the files the widgets read as the app has it.
///
/// It is handed over anew when something it is made of changes, once the hand
/// rests: a brush changes many days in a row. What they have already does not
/// wake them again.
class WidgetHandover {
  WidgetHandover({required this._make, required this._save});

  /// What the file is to say now, or null to leave it as it is.
  final FutureOr<Map<String, Object?>?> Function() _make;

  /// Whether it got there.
  final Future<bool> Function(Map<String, Object?> file) _save;

  static const _rest = Duration(milliseconds: 500);

  final _lock = Lock();
  List<StreamSubscription<Object?>> _changes = const [];
  Timer? _timer;

  /// The file as the widgets last got it.
  String? _saved;

  /// Whether a change is still on its way.
  bool get isWaiting => _timer?.isActive ?? false;

  /// Hands it over now, and whenever one of [sources] changes.
  void follow(Iterable<RxInterface<Object?>> sources) {
    stop();
    void onChange(Object? _) {
      _timer?.cancel();
      _timer = Timer(_rest, () => unawaited(refresh()));
    }

    _changes = [for (final source in sources) source.listen(onChange)];
    unawaited(refresh());
  }

  void stop() {
    for (final changes in _changes) {
      unawaited(changes.cancel());
    }
    _changes = const [];
    _timer?.cancel();
  }

  Future<void> refresh() {
    _timer?.cancel();
    return _lock.synchronized(() async {
      if (await _make() case final file? when jsonEncode(file) != _saved) {
        await _put(file);
      }
    });
  }

  /// Hands it over even if the widgets should have it already.
  Future<void> again() {
    _saved = null;
    return refresh();
  }

  /// Has the file say [file], whatever is in it now. Whether it does then.
  Future<bool> replace(Map<String, Object?> file) {
    _timer?.cancel();
    return _lock.synchronized(() => _put(file));
  }

  Future<bool> _put(Map<String, Object?> file) async {
    final isSaved = await _save(file);
    _saved = isSaved ? jsonEncode(file) : null;
    return isSaved;
  }
}
