import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A scene behind the calendar, its ground at the foot. It changes softly into
/// the next one.
class PixelSceneView extends StatelessWidget {
  const PixelSceneView({
    super.key,
    required this.scene,
    required this.isNight,
    required this.moves,
  });

  /// So many dots of the ground are to stay clear of what lies over a scene.
  /// The rest are hills and trees far away.
  static const _clearDots = 72;

  /// How high that is where the scene is [width] wide.
  static double clearHeight(BuildContext context, double width) =>
      _clearDots *
      _ScenePlace.dotFor(width, MediaQuery.devicePixelRatioOf(context));

  final PixelScene scene;
  final bool isNight;
  final bool moves;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 460),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: _Scene(
        key: ValueKey((scene, isNight)),
        scene: scene,
        isNight: isNight,
        // One that leaves would only cost its frames.
        moves: moves && !MediaQuery.disableAnimationsOf(context),
      ),
    ),
  );
}

class _Scene extends StatefulWidget {
  const _Scene({
    super.key,
    required this.scene,
    required this.isNight,
    required this.moves,
  });

  final PixelScene scene;
  final bool isNight;
  final bool moves;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> {
  /// The whole picture as it is now, one pixel for each of its dots.
  final _picture = ValueNotifier<ui.Image?>(null);
  bool _hasPicture = false;

  /// There while it moves.
  WhileShown? _moving;

  late final _SceneFrames _frames = _SceneFrames.take(
    widget.scene,
    isNight: widget.isNight,
  );
  int _frame = 0;

  @override
  void initState() {
    super.initState();
    if (_frames.images != null) {
      _open();
    } else {
      unawaited(
        _frames.ready.then((_) {
          if (!mounted) return;
          _open();
          _follow();
        }),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(_Scene oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.moves != widget.moves) {
      if (!widget.moves) _stand();
      _follow();
    }
  }

  @override
  void dispose() {
    _moving?.dispose();
    _picture.value?.dispose();
    _picture.dispose();
    _frames.giveBack();
    super.dispose();
  }

  /// The first picture. [_follow] tells whether it goes on from there.
  void _open() {
    if (_frames.images == null) return;
    if (widget.moves) {
      _show(0);
    } else {
      _stand();
    }
  }

  /// Moves only where somebody can see it: not under a sheet or on another
  /// tab, and not where nothing is to move.
  void _follow() {
    final isFront = ModalRoute.isCurrentOf(context) ?? true;
    final isShown = TickerMode.valuesOf(context).enabled;
    final shouldRun =
        widget.moves && isFront && isShown && _frames.images != null;
    if (shouldRun == (_moving != null)) return;
    if (shouldRun) {
      _moving = WhileShown(PixelScene.frameTime, _step);
    } else {
      _moving?.dispose();
      _moving = null;
    }
  }

  void _step() {
    if (_isOnScreen) _show((_frame + 1) % widget.scene.frames);
  }

  /// What is left of it under the top bar alone is blurred: no frame is worth
  /// drawing the screen for there.
  bool get _isOnScreen {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    final top = box.localToGlobal(Offset.zero).dy;
    final bar = MediaQuery.viewPaddingOf(context).top + kToolbarHeight;
    return top < MediaQuery.sizeOf(context).height &&
        top + box.size.height > bar;
  }

  /// The frame that looks best on its own.
  void _stand() {
    if (_frames.images == null) return;
    _draw([for (var i = 0; i <= widget.scene.still; i++) i], over: null);
    _frame = widget.scene.still;
  }

  void _show(int frame) {
    _draw([frame], over: frame == 0 ? null : _picture.value);
    _frame = frame;
  }

  /// Each frame holds what changed since the one before, the first all of it.
  void _draw(List<int> frames, {required ui.Image? over}) {
    final (:sky, :ground) = _frames.images!;
    final columns = widget.scene.columns;
    final plain = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (over != null) canvas.drawImage(over, Offset.zero, plain);
    void part(ui.Image sheet, int frame, int top, int height) {
      const width = PixelScene.width * 1.0;
      canvas.drawImageRect(
        sheet,
        Rect.fromLTWH(
          frame % columns * width,
          (frame ~/ columns * height).toDouble(),
          width,
          height.toDouble(),
        ),
        Rect.fromLTWH(0, top.toDouble(), width, height.toDouble()),
        plain,
      );
    }

    for (final frame in frames) {
      part(sky, frame, 0, PixelScene.skyHeight);
      part(ground, frame, PixelScene.skyHeight, PixelScene.groundHeight);
    }
    final recorded = recorder.endRecording();
    final next = recorded.toImageSync(PixelScene.width, PixelScene.height);
    recorded.dispose();
    final last = _picture.value;
    _picture.value = next;
    last?.dispose();
    // Every other picture is only painted: building anything anew here has
    // the whole page laid out again, several times a second.
    if (!_hasPicture) setState(() => _hasPicture = true);
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: CustomPaint(
      painter: _ScenePainter(
        _picture,
        sky: widget.scene.skyAt(isNight: widget.isNight),
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
      size: Size.infinite,
      // The ground stands there already while its frames are read.
      child: _hasPicture
          ? const SizedBox.expand()
          : LayoutBuilder(
              builder: (context, constraints) {
                final place = _ScenePlace(
                  constraints.biggest,
                  MediaQuery.devicePixelRatioOf(context),
                );
                return Stack(
                  children: [
                    Positioned(
                      left: place.left,
                      bottom: 0,
                      width: PixelScene.width * place.dot,
                      height: PixelScene.groundHeight * place.dot,
                      child: Image.asset(
                        widget.scene.stillGround(isNight: widget.isNight),
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                );
              },
            ),
    ),
  );
}

/// All frames of a scene in one light. Months that turn over each other show
/// the same ones: the one that comes takes them over from the one that goes.
class _SceneFrames {
  _SceneFrames._(this._scene, this._isNight);

  static final _inUse = <(PixelScene, bool), _SceneFrames>{};

  /// Whoever takes them has to give them back.
  static _SceneFrames take(PixelScene scene, {required bool isNight}) =>
      (_inUse[(scene, isNight)] ??= _SceneFrames._(scene, isNight))
        .._users += 1;

  final PixelScene _scene;
  final bool _isNight;
  int _users = 0;

  /// Null until they are read, and where that did not work.
  ({ui.Image sky, ui.Image ground})? images;
  late final Future<void> ready = _load();

  void giveBack() {
    _users--;
    if (_users > 0) return;
    _inUse.remove((_scene, _isNight));
    _release();
  }

  void _release() {
    images?.sky.dispose();
    images?.ground.dispose();
    images = null;
  }

  static Future<ui.Image> _read(String path) async {
    final buffer = await rootBundle.loadBuffer(path);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }

  Future<void> _load() async {
    try {
      // One after the other: they are the largest pictures of the app.
      final sky = await _read(_scene.skyFrames(isNight: _isNight));
      final ground = await _read(_scene.groundFrames(isNight: _isNight));
      images = (sky: sky, ground: ground);
    } catch (error, stack) {
      reportError(error, stack);
    }
    // Nobody waited for them.
    if (_users == 0) _release();
  }
}

/// How large the dots are, and where the picture begins: in the middle, and on
/// whole pixels of the screen, so that all of its dots are alike.
class _ScenePlace {
  _ScenePlace(Size size, double pixelRatio)
    : dot = dotFor(size.width, pixelRatio) {
    left =
        ((size.width - PixelScene.width * dot) / 2 * pixelRatio).round() /
        pixelRatio;
  }

  /// So many of its dots are mirrored on either side where it is too narrow.
  static const margin = 24;

  /// Smaller ones would no longer look like it.
  static const _least = 1.5;

  /// The smallest that still fill the whole [width].
  static double dotFor(double width, double pixelRatio) {
    var pixels = math.max(1, (_least * pixelRatio).round());
    while ((PixelScene.width + 2 * margin) * pixels / pixelRatio < width) {
      pixels++;
    }
    return pixels / pixelRatio;
  }

  final double dot;
  late final double left;
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.picture, {required this.sky, required this.pixelRatio})
    : super(repaint: picture);

  final ValueNotifier<ui.Image?> picture;
  final SceneSky sky;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final image = picture.value;
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [sky.top, image == null ? sky.horizon : sky.low],
        ).createShader(bounds),
    );
    if (image == null) return;
    final place = _ScenePlace(size, pixelRatio);
    final paint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    final width = PixelScene.width * place.dot;
    final top = size.height - PixelScene.height * place.dot;
    void strip(int from, int dots, Rect to) => canvas.drawImageRect(
      image,
      Rect.fromLTWH(
        from.toDouble(),
        0,
        dots.toDouble(),
        PixelScene.height * 1.0,
      ),
      to,
      paint,
    );
    final all = Rect.fromLTWH(
      place.left,
      top,
      width,
      PixelScene.height * place.dot,
    );
    strip(0, PixelScene.width, all);
    if (place.left <= 0) return;
    final margin = math.min(
      _ScenePlace.margin,
      (place.left / place.dot).ceil(),
    );
    final side = margin * place.dot;
    // Mirrored, so that nothing breaks off at the seam.
    canvas
      ..save()
      ..translate(2 * place.left, 0)
      ..scale(-1, 1);
    strip(0, margin, Rect.fromLTWH(place.left, top, side, all.height));
    canvas
      ..restore()
      ..save()
      ..translate(2 * all.right, 0)
      ..scale(-1, 1);
    strip(
      PixelScene.width - margin,
      margin,
      Rect.fromLTWH(all.right - side, top, side, all.height),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter oldDelegate) =>
      oldDelegate.picture != picture ||
      oldDelegate.sky != sky ||
      oldDelegate.pixelRatio != pixelRatio;
}
