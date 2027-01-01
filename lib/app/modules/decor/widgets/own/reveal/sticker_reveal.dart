import 'dart:async';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/new_sticker.dart';
import 'package:duty_it/app/modules/decor/widgets/own/reveal/reveal_painter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows how a new sticker comes off its sheet. A tap goes to the end of it,
/// where it can be tilted in the light.
class StickerReveal extends StatefulWidget {
  const StickerReveal({
    super.key,
    required this.picture,
    required this.name,
    required this.isHologram,
    required this.onDone,
  });

  final ui.Image picture;
  final String name;
  final bool isHologram;
  final VoidCallback onDone;

  @override
  State<StickerReveal> createState() => _StickerRevealState();
}

class _StickerRevealState extends State<StickerReveal>
    with TickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (RevealTimes.end * 1000).round()),
  )..addListener(_feel);

  /// It floats for a while and comes to rest.
  late final _sway = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );
  late final _release = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..addListener(_settle);
  final _tilt = ValueNotifier(Offset.zero);
  Offset _letGo = Offset.zero;

  NewSticker? _sticker;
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
    _time.dispose();
    _sway.dispose();
    _release.dispose();
    _tilt.dispose();
    _sticker?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    NewSticker? sticker;
    try {
      sticker = await NewSticker.of(widget.picture);
    } catch (error, stack) {
      unawaited(reportError(error, stack));
    }
    if (!mounted) return sticker?.dispose();
    setState(() => _sticker = sticker);
    if (sticker == null || DuoMotion.durationOf(context) == Duration.zero) {
      _time.value = 1;
      return;
    }
    unawaited(_time.forward());
    unawaited(_sway.forward());
  }

  // ---------- What a hand feels of it ----------

  static final _beats = <(double, Future<void> Function())>[
    for (var i = 0; i < RevealTimes.pulls; i++)
      (
        RevealTimes.feed.$1 +
            (RevealTimes.feed.$2 - RevealTimes.feed.$1) *
                (i + .5) /
                RevealTimes.pulls,
        HapticFeedback.selectionClick,
      ),
    (RevealTimes.cut.$1, HapticFeedback.lightImpact),
    (RevealTimes.peel.$1 + .15, HapticFeedback.mediumImpact),
    (RevealTimes.burst.$1, HapticFeedback.heavyImpact),
  ];
  double _felt = 0;

  void _feel() {
    final now = _time.value * RevealTimes.end;
    // Of what was skipped only the last is felt.
    final due = _beats.where((beat) => beat.$1 > _felt && beat.$1 <= now);
    if (due.isNotEmpty && _time.isAnimating) unawaited(due.last.$2());
    _felt = now;
  }

  void _skip() {
    final at = (RevealTimes.fly.$1 + RevealTimes.fly.$2) / 2 / RevealTimes.end;
    if (_sticker == null || _time.value >= at) return;
    _time.forward(from: at);
  }

  // ---------- Tilting it ----------

  static const _most = .55;

  void _pull(DragUpdateDetails details) {
    if (_time.value < 1) return;
    _release.stop();
    final next = _tilt.value + details.delta / 220;
    _tilt.value = Offset(
      next.dx.clamp(-_most, _most),
      next.dy.clamp(-_most, _most),
    );
  }

  void _let(DragEndDetails _) {
    _letGo = _tilt.value;
    _release.forward(from: 0);
  }

  void _settle() =>
      _tilt.value = _letGo * (1 - Curves.elasticOut.transform(_release.value));

  @override
  Widget build(BuildContext context) {
    final sticker = _sticker;
    final shown = CurvedAnimation(
      parent: _time,
      curve: const Interval(.8, .95, curve: Curves.easeOutCubic),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Material(
        color: const Color(0xFF0B0C12),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _skip,
          onPanUpdate: _pull,
          onPanEnd: _let,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (sticker != null)
                ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: RevealPainter(
                        sticker: sticker,
                        isHologram: widget.isHologram,
                        time: _time,
                        sway: _sway,
                        tilt: _tilt,
                      ),
                    ),
                  ),
                ),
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
                child: _Words(name: widget.name, onDone: widget.onDone),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Words extends StatelessWidget {
  const _Words({required this.name, required this.onDone});

  final String name;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.fromLTRB(16, 24, 16, 12),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 6,
          children: [
            Semantics(
              liveRegion: true,
              child: const Text(
                '스티커 완성!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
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
                color: Colors.white.withValues(alpha: .7),
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            AppNormalButton(text: '붙이러 가기', onTap: onDone),
          ],
        ),
      ),
    ),
  );
}
