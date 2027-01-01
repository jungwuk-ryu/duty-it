import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/beads.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_flight.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/sticker_pack.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A new sticker comes in a pack, to be torn open with a finger. It opens by
/// itself when it is tapped or left alone. A tap while the sticker comes out
/// goes to the end, where it can be tilted in the light.
class StickerReveal extends StatefulWidget {
  const StickerReveal({
    super.key,
    required this.picture,
    required this.name,
    required this.isHologram,
    required this.onDone,
    this.id,
    this.pack,
  });

  /// The item it is from now on. With one, the sticker goes to its cell on the
  /// page before, and this page goes without [onDone].
  final String? id;
  final ui.Image picture;
  final String name;
  final bool isHologram;
  final VoidCallback onDone;

  /// What it comes in; another one each time where nothing is said.
  final PackKind? pack;

  @override
  State<StickerReveal> createState() => _StickerRevealState();
}

typedef _Scene = ({NewSticker sticker, StickerPack pack, Beads beads});

class _StickerRevealState extends State<StickerReveal>
    with TickerProviderStateMixin {
  AnimationController _timed(int milliseconds) => AnimationController(
    vsync: this,
    duration: Duration(milliseconds: milliseconds),
  );

  late final _arrival = _timed(780);
  late final _wait = _timed(4200)..addStatusListener(_onWaited);
  late final _tear = _timed(480)
    ..addListener(_feelTear)
    ..addStatusListener(_onTorn);
  late final _opening = _timed((OpenTimes.end * 1000).round())
    ..addListener(_feelOpening);

  /// It hovers for a while and comes to rest.
  late final _sway = _timed(9000);
  late final _release = _timed(900)..addListener(_settle);
  final _tilt = ValueNotifier(Offset.zero);
  Offset _letGo = Offset.zero;

  _Scene? _scene;
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    unawaited(_start());
  }

  @override
  void dispose() {
    for (final each in [_arrival, _wait, _tear, _opening, _sway, _release]) {
      each.dispose();
    }
    _tilt.dispose();
    _forget(_scene);
    super.dispose();
  }

  static void _forget(_Scene? scene) {
    scene?.sticker.dispose();
    scene?.pack.dispose();
    scene?.beads.dispose();
  }

  Future<_Scene> _set() async {
    final sticker = await NewSticker.of(widget.picture);
    final (pack, beads) = await (
      StickerPack.of(
        widget.pack ?? PackKind.next(math.Random()),
        sticker,
        name: widget.name,
      ),
      Beads.open(),
    ).wait;
    return (sticker: sticker, pack: pack, beads: beads);
  }

  Future<void> _start() async {
    _Scene? scene;
    try {
      scene = await _set();
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (!mounted) return _forget(scene);
    setState(() => _scene = scene);
    if (scene == null || DuoMotion.durationOf(context) == Duration.zero) {
      _opening.value = 1;
      return;
    }
    await _arrival.forward().orCancel.catchError((_) {});
    if (!mounted || _tear.value > 0) return;
    unawaited(HapticFeedback.lightImpact());
    unawaited(_wait.forward());
  }

  // ---------- Tearing it open ----------

  /// How far a finger has gone over it.
  double _pulled = 0;
  bool get _isClosed => _scene != null && _opening.value == 0;
  bool get _canTear => _isClosed && _arrival.value > .6;

  void _onWaited(AnimationStatus status) {
    if (status.isCompleted && _pulled == 0) _tearOff();
  }

  void _tearOff() {
    if (!_canTear || _tear.isAnimating) return;
    unawaited(_tear.animateTo(1, curve: Curves.easeInOut));
  }

  int _felt = 0;

  void _feelTear() {
    final now = (_tear.value * 11).floor();
    if (now <= _felt) return;
    _felt = now;
    unawaited(HapticFeedback.selectionClick());
  }

  void _onTorn(AnimationStatus status) {
    if (!status.isCompleted || _opening.value > 0) return;
    unawaited(HapticFeedback.mediumImpact());
    unawaited(_opening.forward());
  }

  static const _beats = [
    ((.98 / OpenTimes.end), HapticFeedback.lightImpact),
    ((1.44 / OpenTimes.end), HapticFeedback.heavyImpact),
  ];
  double _shown = 0;

  void _feelOpening() {
    final now = _opening.value;
    final due = _beats.where((beat) => beat.$1 > _shown && beat.$1 <= now);
    if (due.isNotEmpty && _opening.isAnimating) {
      unawaited(due.last.$2());
      if (due.last == _beats.last) unawaited(_sway.forward());
    }
    _shown = now;
  }

  void _tap() {
    if (_isClosed) return _tearOff();
    const at = 1.3 / OpenTimes.end;
    if (_scene == null || _opening.value >= at) return;
    _opening.forward(from: at);
  }

  // ---------- A finger on it ----------

  static const _most = .55;

  void _pull(DragUpdateDetails details) {
    if (_isClosed) {
      if (!_canTear || _tear.isAnimating) return;
      final wide = math.min(MediaQuery.widthOf(context), 520) * .58;
      _pulled += details.delta.dx.abs();
      _tear.value = _pulled / wide;
      return;
    }
    if (_opening.value < 1) return;
    _release.stop();
    final next = _tilt.value + details.delta / 220;
    _tilt.value = Offset(
      next.dx.clamp(-_most, _most),
      next.dy.clamp(-_most, _most),
    );
  }

  void _let(DragEndDetails _) {
    // What is begun is finished.
    if (_isClosed) return _tear.value > 0 ? _tearOff() : null;
    _letGo = _tilt.value;
    _release.forward(from: 0);
  }

  void _settle() =>
      _tilt.value = _letGo * (1 - Curves.elasticOut.transform(_release.value));

  // ---------- Off to its cell ----------

  void _leave() {
    final (scene, id, route) = (_scene, widget.id, ModalRoute.of(context));
    if (scene == null ||
        id == null ||
        route == null ||
        !route.isCurrent ||
        DuoMotion.durationOf(context) == Duration.zero) {
      return widget.onDone();
    }
    final room = _roomOf(scene);
    final stage = RevealStage(
      context.size!,
      pack: scene.pack,
      sticker: scene.sticker,
    );
    StickerFlight.start(
      context,
      id: id,
      sticker: scene.sticker,
      from: stage.goal,
      turn: RevealPainter.restingTurn(_sway.value, _tilt.value),
      shade: room.stickerShade,
      table: CustomPaint(
        painter: RevealPainter(
          sticker: scene.sticker,
          pack: scene.pack,
          beads: scene.beads,
          room: room,
          isHologram: widget.isHologram,
          arrival: kAlwaysCompleteAnimation,
          wait: kAlwaysDismissedAnimation,
          tear: kAlwaysCompleteAnimation,
          opening: kAlwaysCompleteAnimation,
          sway: kAlwaysCompleteAnimation,
          tilt: const AlwaysStoppedAnimation(Offset.zero),
          isLeft: true,
        ),
      ),
      words: Material(
        type: MaterialType.transparency,
        child: _Words(name: widget.name, ink: room.ink, onDone: () {}),
      ),
      onGone: () => _forget(scene),
    );
    // The flight has it now.
    _scene = null;
    // Gone at once. It is popped all the same: GetX goes on taking a page that
    // was removed for the one in front, and would not open it again.
    Navigator.of(context)
      ..pop()
      ..finalizeRoute(route);
  }

  RevealRoom _roomOf(_Scene? scene) => RevealRoom(
    hue: scene?.sticker.hue,
    isNight: Theme.of(context).brightness == Brightness.dark,
  );

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    final room = _roomOf(scene);
    final isNight = room.isNight;
    const from = OpenTimes.words;
    final shown = CurvedAnimation(
      parent: _opening,
      curve: Interval(
        from.$1 / OpenTimes.end,
        from.$2 / OpenTimes.end,
        curve: Curves.easeOutCubic,
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isNight ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Material(
        color: room.color,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _tap,
          onPanUpdate: _pull,
          onPanEnd: _let,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (scene != null)
                ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: RevealPainter(
                        sticker: scene.sticker,
                        pack: scene.pack,
                        beads: scene.beads,
                        room: room,
                        isHologram: widget.isHologram,
                        arrival: _arrival,
                        wait: _wait,
                        tear: _tear,
                        opening: _opening,
                        sway: _sway,
                        tilt: _tilt,
                      ),
                    ),
                  ),
                ),
              _Hint(wait: _wait, tear: _tear, ink: room.ink),
              AnimatedBuilder(
                animation: shown,
                builder: (context, child) => IgnorePointer(
                  ignoring: shown.value < .5,
                  child: Opacity(
                    opacity: shown.value,
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - shown.value)),
                      child: child,
                    ),
                  ),
                ),
                child: _Words(name: widget.name, ink: room.ink, onDone: _leave),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How to open it, for as long as it is closed.
class _Hint extends StatelessWidget {
  const _Hint({required this.wait, required this.tear, required this.ink});

  final Animation<double> wait;
  final Animation<double> tear;
  final Color ink;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 24, 16, 48),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: AnimatedBuilder(
            animation: Listenable.merge([wait, tear]),
            builder: (context, child) {
              final there =
                  (wait.value * 9).clamp(0.0, 1.0) *
                  (1 - tear.value * 6).clamp(0.0, 1.0);
              return Opacity(
                opacity: there,
                child: Transform.translate(
                  offset: Offset(
                    7 * math.sin(wait.value * 2.4 * 2 * math.pi),
                    0,
                  ),
                  child: child,
                ),
              );
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Text(
                  '밀어서 뜯기',
                  style: TextStyle(
                    color: ink.withValues(alpha: .72),
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.4,
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 20,
                  color: ink.withValues(alpha: .72),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Words extends StatelessWidget {
  const _Words({required this.name, required this.ink, required this.onDone});

  final String name;
  final Color ink;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.fromLTRB(16, 24, 16, 12),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 4,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                '스티커 완성!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.6,
                  height: 1.35,
                ),
              ),
            ),
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: ink.withValues(alpha: .66),
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 20),
            AppNormalButton(text: '붙이러 가기', onTap: onDone),
          ],
        ),
      ),
    ),
  );
}
