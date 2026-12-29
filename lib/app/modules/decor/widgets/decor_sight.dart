import 'dart:async';

import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// Tells when the window has another size or the keyboard comes up.
class _Room with WidgetsBindingObserver {
  _Room(this._onChange);

  final VoidCallback _onChange;

  @override
  void didChangeMetrics() => _onChange();
}

/// Has a page keep in sight what its calendar is decorated with right now,
/// also when the tools or the keyboard take more of the page.
mixin DecorSight<T extends StatefulWidget> on State<T> {
  /// Null where nothing can be decorated.
  final DecorController? decorating = DecorController.current;

  final _changes = <StreamSubscription<Object?>>[];
  late final _room = _Room(_follow);
  bool _isToSee = false;
  Timer? _settled;

  /// How much of the page is covered at its foot.
  double? _covered;

  /// Scrolls to it. Called when things have their places, and once more after
  /// they stopped moving.
  void seeDecor(DecorController decor);

  @override
  void initState() {
    super.initState();
    if (decorating case final decor?) {
      _changes.addAll([
        for (final change in <Stream<Object?>>[
          decor.isOn.stream,
          decor.tool.stream,
          decor.writesTitle.stream,
          decor.book.decor.stream,
          Get.find<CalendarViewController>().selectedDayChanges,
        ])
          change.listen((_) => _follow()),
      ]);
      WidgetsBinding.instance.addObserver(_room);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = MediaQuery.paddingOf(context).bottom;
    if (_covered case final before? when before != covered) _follow();
    _covered = covered;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_room);
    _settled?.cancel();
    for (final change in _changes) {
      unawaited(change.cancel());
    }
    super.dispose();
  }

  void _follow() {
    if (!(decorating?.isOn.value ?? false)) return;
    // Once for all that changed at a time: only the next frame tells where
    // things are after a jump.
    if (!_isToSee) {
      _isToSee = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _isToSee = false;
        _see();
      });
    }
    // A paper takes its room little by little.
    final motion = DuoMotion.durationOf(context);
    _settled?.cancel();
    if (motion > Duration.zero) {
      _settled = Timer(motion + const Duration(milliseconds: 40), _see);
    }
  }

  void _see() {
    if (mounted && decorating!.isOn.value) seeDecor(decorating!);
  }
}
