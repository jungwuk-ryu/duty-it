import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/sticker_heap.dart';
import 'package:duty_it/app/core/utils/frame_clock.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/bag_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/loose_print.dart';
import 'package:duty_it/app/modules/decor/widgets/ground_sight.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:duty_it/app/services/tilt/phone_tilt.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A clear bag behind the calendar, with stickers loose in it. They roll to
/// where the phone is held down, and hop at the touch of a finger.
///
/// It draws nothing while they lie still.
class StickerBagView extends StatefulWidget {
  const StickerBagView({
    super.key,
    required this.goods,
    required this.isNight,
    required this.moves,
    this.pours = false,
  });

  /// What is in it, one of each. They come several times where there is room.
  final List<DecorItem> goods;
  final bool isNight;
  final bool moves;

  /// Whether they fall in, rather than lie there already.
  final bool pours;

  /// So much of its foot is to stay clear of what lies over it, where the bag
  /// is [width] wide.
  static double clearHeight(double width) => (width * .32).clamp(100.0, 176.0);

  static double _unitFor(double width) => (width * .078).clamp(25.0, 38.0);

  @override
  State<StickerBagView> createState() => _StickerBagViewState();
}

class _StickerBagViewState extends State<StickerBagView> {
  final _scene = BagScene();
  final _changes = ValueNotifier(0);
  late final _clock = FrameClock(_tick);
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<Offset>? _tilting;
  bool _isAway = false;

  Size _size = Size.zero;
  double _unit = 0;
  double _pixelRatio = 1;

  ui.Image? _still;
  Size _stillSize = Size.zero;
  Timer? _baking;

  @override
  void initState() {
    super.initState();
    _scene.isNight = widget.isNight;
    _lifecycle = AppLifecycleListener(
      onShow: () {
        _isAway = false;
        // What was drawn on the graphics chip may be gone by now.
        _stir();
        _follow();
      },
      onHide: () {
        _isAway = true;
        _follow();
      },
    );
    unawaited(_readFilm());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(StickerBagView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isOther = !listEquals(oldWidget.goods, widget.goods);
    if (oldWidget.isNight != widget.isNight) {
      _scene
        ..isNight = widget.isNight
        ..forgetPrints();
      _stir();
    }
    if (isOther) _fill();
    if (isOther || oldWidget.isNight != widget.isNight) unawaited(_print());
    if (oldWidget.moves != widget.moves) _follow();
    _lieDownIfStill();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _clock.stop();
    _looking?.cancel();
    _baking?.cancel();
    unawaited(_tilting?.cancel());
    _changes.dispose();
    _still?.dispose();
    _scene
      ..forgetPrints()
      ..film?.dispose();
    super.dispose();
  }

  // ---------- What is in it ----------

  /// The bag is so large from now on.
  void _fit(Size size, double pixelRatio) {
    if (size == _size && pixelRatio == _pixelRatio || size.isEmpty) return;
    final unit = StickerBagView._unitFor(size.width);
    final isOther = unit != _unit || pixelRatio != _pixelRatio;
    _size = size;
    _unit = unit;
    _pixelRatio = pixelRatio;
    _scene.foot = StickerBagView.clearHeight(size.width);
    if (_scene.heap case final heap?) {
      heap.resize(size);
      if (isOther) _fill();
    } else {
      _scene.heap = StickerHeap(size);
      _fill();
      if (!widget.pours || !widget.moves) _scene.heap!.settle();
    }
    if (isOther) {
      _scene.forgetPrints();
      unawaited(_print());
    }
    _lieDownIfStill();
    _stir();
    // Nobody can tell yet whether it is in sight.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _go();
    });
  }

  void _fill() {
    final goods = widget.goods;
    final heap = _scene.heap;
    if (heap == null) return;
    final sizes = [for (final item in goods) LoosePrint.sizeOf(item, _unit)];
    if (goods.isEmpty) return heap.fill(const []);
    final each =
        sizes.fold(0.0, (sum, size) => sum + size.width * size.height) /
        sizes.length;
    // They lie loosely, and a little higher than what is clear.
    final count = (_size.width * _scene.foot * .82 / each).round().clamp(8, 30);
    heap.fill([
      for (var i = 0; i < count; i++)
        (id: goods[i % goods.length].id, size: sizes[i % goods.length]),
    ]);
    _stir();
    _go();
  }

  int _run = 0;

  /// Prints what is in it, in the light there is.
  Future<void> _print() async {
    final run = ++_run;
    final isNight = widget.isNight;
    if (_unit == 0) return;
    final goods = {for (final item in widget.goods) item.id: item};
    for (final id in [..._scene.prints.keys]) {
      if (!goods.containsKey(id)) _scene.prints.remove(id)!.dispose();
    }
    for (final MapEntry(key: id, value: item) in goods.entries) {
      if (_scene.prints.containsKey(id)) continue;
      LoosePrint? print;
      try {
        print = await LoosePrint.of(
          item,
          unit: _unit,
          pixelRatio: _pixelRatio,
          isNight: isNight,
        );
      } catch (error, stack) {
        unawaited(reportError(error, stack));
      }
      if (!mounted || run != _run) return print?.dispose();
      if (print != null) _scene.prints[id] = print;
      _stir();
    }
  }

  Future<void> _readFilm() async {
    BagFilm? film;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/sticker_film.frag',
      );
      film = BagFilm(program.fragmentShader(), await openPackPicture('clear'));
    } catch (error, stack) {
      // The bag can do without the light on it.
      unawaited(reportError(error, stack));
    }
    if (!mounted) return film?.dispose();
    _scene.film = film;
    _stir();
  }

  // ---------- Rolling ----------

  bool get _moves => widget.moves && !MediaQuery.disableAnimationsOf(context);

  /// Listens to how the phone is held only where somebody can see it: not
  /// under a sheet or on another tab.
  void _follow() {
    final isFront = ModalRoute.isCurrentOf(context) ?? true;
    final isShown = TickerMode.valuesOf(context).enabled;
    final shouldRun = _moves && isFront && isShown && !_isAway;
    if (shouldRun == (_tilting != null)) return;
    if (shouldRun) {
      _tilting = PhoneTilt.changes.listen(_hold, onError: (_) {});
      _go();
    } else {
      unawaited(_tilting?.cancel());
      _tilting = null;
      _clock.stop();
      _looking?.cancel();
      _lieDownIfStill();
    }
  }

  void _hold(Offset pull) {
    _scene.held = Offset.lerp(_scene.held, pull, .4)!;
    _scene.heap?.pull(_scene.held);
    _go();
  }

  void _go() {
    final heap = _scene.heap;
    if (_tilting == null || heap == null || heap.isResting) return;
    if (_clock.isRunning) return;
    isGroundInSight(context) ? _clock.start() : _waitForSight();
  }

  Timer? _looking;

  /// Scrolled away in the middle of it, they go on once they are back.
  void _waitForSight() {
    _clock.stop();
    _looking?.cancel();
    _looking = Timer(const Duration(milliseconds: 400), _go);
  }

  void _tick(int sixtieths) {
    final heap = _scene.heap!;
    if (!isGroundInSight(context)) return _waitForSight();
    for (var i = 0; i < sixtieths; i++) {
      heap.step();
    }
    if (heap.isResting) _clock.stop();
    _stir();
  }

  /// Held still, they lie as if the phone was upright.
  void _lieDownIfStill() {
    final heap = _scene.heap;
    if (_moves || heap == null) return;
    _scene.held = StickerHeap.upright;
    heap
      ..pull(StickerHeap.upright)
      ..settle();
    _stir();
  }

  void _poke(TapUpDetails details) {
    final heap = _scene.heap;
    if (_tilting == null || heap == null) return;
    final Offset(:dx, :dy) = details.localPosition;
    if (!heap.poke(Offset(dx, dy - _size.height))) return;
    unawaited(HapticFeedback.selectionClick());
    _go();
  }

  // ---------- The picture of it ----------

  /// It looks different now.
  void _stir() {
    _still?.dispose();
    _still = null;
    _changes.value++;
    _baking?.cancel();
    _baking = _clock.isRunning
        ? null
        : Timer(const Duration(milliseconds: 260), _bake);
  }

  /// Makes one picture of all that lies still, which is all there is to draw
  /// while somebody scrolls past it.
  void _bake() {
    if (_clock.isRunning || _size.isEmpty) return;
    final recorder = ui.PictureRecorder();
    _scene.paint(Canvas(recorder)..scale(_pixelRatio), _size);
    final drawn = recorder.endRecording();
    _still = drawn.toImageSync(
      (_size.width * _pixelRatio).ceil(),
      (_size.height * _pixelRatio).ceil(),
    );
    _stillSize = _size;
    drawn.dispose();
    _changes.value++;
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          _fit(
            constraints.biggest,
            math.min(MediaQuery.devicePixelRatioOf(context), 3),
          );
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _moves ? _poke : null,
            child: CustomPaint(
              painter: BagPainter(
                _scene,
                still: () => switch (_still) {
                  final still? => (still, _stillSize),
                  null => null,
                },
                changes: _changes,
              ),
              size: Size.infinite,
            ),
          );
        },
      ),
    ),
  );
}
