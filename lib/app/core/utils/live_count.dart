import 'dart:async';

import 'package:get/get.dart';

/// A count that starts over whenever what it counts changes, such as the one
/// on a filter page's button.
class LiveCount<T extends Object> {
  /// Most counts change at once. One that takes longer leaves the last, which
  /// is about something else, in sight for no longer than this.
  static const _changeover = Duration(milliseconds: 100);

  final Rxn<T> _shown = Rxn();
  int _revision = 0;
  Timer? _outdated;

  /// Null while nobody can tell.
  T? get value => _shown.value;

  /// Shows what [counting] comes to, and until then what it calls `show`
  /// with. It can stop once `isCurrent` says that nobody waits for it.
  Future<void> restart(
    Future<T?> Function(void Function(T? soFar) show, bool Function() isCurrent)
    counting,
  ) async {
    final revision = ++_revision;
    _outdated?.cancel();
    bool isCurrent() => revision == _revision;
    void show(T? count) {
      if (!isCurrent()) return;
      _outdated?.cancel();
      _shown.value = count;
    }

    _outdated = Timer(_changeover, () => show(null));
    show(await counting(show, isCurrent));
  }

  void clear() {
    stop();
    _shown.value = null;
  }

  /// Leaves the last count as it is, for good.
  void stop() {
    _revision++;
    _outdated?.cancel();
  }
}
