import 'dart:async';
import 'dart:math' as math;

import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duit_top_app_bar.dart';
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

/// Where something would have to be scrolled to for it to stand right under
/// the bar on top, and right over what is at the foot.
typedef PlaceOnPage = ({double atTop, double atFoot});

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

  /// For the calendar.
  final calendarKey = GlobalKey();

  /// For the frame around what is worked on, and the days that are counted.
  /// Each page has its own: both are there while one fades into the other.
  final frameKey = GlobalKey(debugLabel: 'decorated day');
  final countKey = GlobalKey(debugLabel: 'days to the D-day');

  /// That of the page around [context].
  static DecorSight? around(BuildContext context) =>
      context.findAncestorStateOfType<DecorSight>();

  /// Of the page the calendar is on, under a [DuitTopAppBarSliver].
  ScrollController get calendarsPage;

  /// Whether the day that is counted down to stands on the calendar.
  bool get countsOnCalendar;

  /// Whether duties are painted on the calendar.
  bool get isPainted => false;

  bool get _isWorkedOn => isPainted || (decorating?.isOn.value ?? false);

  /// Between the bar on top, which blurs what is right under it, and the name
  /// of the month.
  static const air = 26.0;

  /// Enough for the title above it to be clear of that blur as well.
  static const _titleAir = 40.0;

  double get _airNow {
    final decor = decorating;
    return decor != null &&
            decor.isOn.value &&
            (decor.writesTitle.value ||
                decor.decor.titleOf(decor.month) != null)
        ? _titleAir
        : air;
  }

  /// Goes right above the calendar. While the month is worked on and keeps
  /// clear of the blur, this has what is above it stay under the bar with all
  /// it has. [gap] is what is between the two at any time.
  Widget roomAbove({required double gap}) {
    _roomHeight = _isWorkedOn ? math.max(0, _airNow - gap) : 0;
    final room = SizedBox(width: double.infinity, height: _roomHeight);
    return KeyedSubtree(
      key: _roomKey,
      child: DuoMotion.durationOf(context) == Duration.zero
          ? room
          : AppAnimatedSize(child: room),
    );
  }

  final _roomKey = GlobalKey();
  double _roomHeight = 0;

  /// What the room above the calendar is still to grow by.
  double get _roomToCome =>
      switch (_roomKey.currentContext?.findRenderObject()) {
        final RenderBox box when box.hasSize => _roomHeight - box.size.height,
        _ => 0,
      };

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
        decor.isOn.listen((on) => on ? keepPlace() : giveBackPlace()),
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
    final decor = decorating;
    // What is done in a tray opened wide is not about any day.
    if (decor == null || !decor.isOn.value || decor.isSorting) return;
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

  /// Where the page was before the tools came and moved it.
  double? _before;

  void keepPlace() {
    if (calendarsPage.hasClients) _before ??= calendarsPage.offset;
  }

  /// Once the tools are gone. Whoever began further down than the calendar has
  /// that in sight.
  void giveBackPlace() => WidgetsBinding.instance.addPostFrameCallback((_) {
    // From the brush to the stickers, or back.
    if (!mounted || _isWorkedOn) return;
    final before = _before;
    _before = null;
    if (before == null || !calendarsPage.hasClients) return;
    final calendar = placeOf(calendarKey);
    scrollTo(
      calendar == null
          ? before
          : math.min(before, math.max(0, calendar.atTop - _titleAir)),
      calendarsPage,
    );
  });

  /// Once things have their places, and once more after they stopped moving.
  void _see() {
    final decor = decorating!;
    if (!mounted ||
        !decor.isOn.value ||
        decor.isSorting ||
        !calendarsPage.hasClients) {
      return;
    }
    final calendar = placeOf(calendarKey);
    if (calendar == null) return;
    var target = calendar.atTop - _airNow;
    switch (decor.tool.value) {
      case DecorTool.paper:
        // The ground of a scene is at the calendar's foot.
        if (decor.decor.sceneOf(decor.month) != null) {
          target = math.max(target, calendar.atFoot + 18);
        }
      case DecorTool.text when decor.writesTitle.value:
        break;
      case DecorTool.dDay:
        if (!countsOnCalendar) continue day;
        if (placeOf(countKey) case final count?) {
          target = math.max(target, count.atFoot + 12);
        }
        continue day;
      day:
      case _:
        if (placeOf(frameKey) case final frame?) {
          target = math.max(target, frame.atFoot + 12);
          target = math.min(target, frame.atTop - 40);
        }
    }
    scrollTo(math.max(0, target), calendarsPage);
  }

  /// Of something on the calendar.
  PlaceOnPage? placeOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    final page = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || page is! RenderBox) return null;
    final at =
        box.localToGlobal(Offset.zero, ancestor: page).dy +
        calendarsPage.offset +
        _roomToCome;
    final foot = page.size.height - MediaQuery.paddingOf(context).bottom;
    return (
      atTop: at - DuitTopAppBarSliver.extentOf(context),
      atFoot: at + box.size.height - foot,
    );
  }

  void scrollTo(double offset, ScrollController scroll) {
    if (!scroll.hasClients) return;
    final target = math.min(offset, scroll.position.maxScrollExtent);
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(target);
    } else {
      scroll.animateTo(
        target,
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    }
  }
}
