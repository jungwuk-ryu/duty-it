import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/decor/controllers/own_item_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/own/glints.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/eager_pan_recognizer.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Asks what of the photo is meant.
class OwnCut extends StatelessWidget {
  const OwnCut({super.key, required this.controller});

  final OwnItemController controller;

  String get _hint => controller.isLooking.value
      ? '사진에서 물건을 찾고 있어요'
      : controller.choice.value?.isEmpty ?? true
      ? '사진에서 톡 눌러 골라요'
      : '더 누르거나 손가락으로 두르면 이어서 더해져요';

  @override
  Widget build(BuildContext context) => Obx(() {
    final isLooking = controller.isLooking.value;
    final choice = controller.choice.value;
    final line = choice?.lastLine;
    return QuestionPage(
      title: '내 스티커 만들기',
      question: '무엇을 스티커로 만들까요?',
      note: _hint,
      sectionGap: 16,
      sections: [
        _Photo(controller, key: const ValueKey('photo')),
        if (!isLooking && choice != null && choice.things.isNotEmpty)
          _Things(
            names: choice.names,
            isChosen: choice.isChosen,
            onTap: controller.toggle,
          ),
        if (line != null)
          AppSegmentedControl(
            segments: const [
              AppSegment(value: true, label: '물건에 맞추기'),
              AppSegment(value: false, label: '그린 그대로'),
            ],
            selected: line.snaps,
            onSelected: (snaps) => controller.snap(snaps: snaps),
          ),
        if (!isLooking && controller.isUnsure.value)
          const RecordNote('환자 정보가 보이는 화면이나 서류 사진은 쓰지 마세요', top: 0),
      ],
      button: TwoButtons(
        quiet: '되돌리기',
        onQuiet: controller.canUndo ? controller.undo : null,
        main: '다음',
        onMain: isLooking || controller.isCutting || controller.mask == null
            ? null
            : controller.takeCut,
      ),
      onBack: controller.leaveStep,
    );
  });
}

/// The things the phone found, by name.
class _Things extends StatelessWidget {
  const _Things({
    required this.names,
    required this.isChosen,
    required this.onTap,
  });

  final List<String> names;
  final bool Function(int thing) isChosen;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '사진에서 찾은 것',
    child: Wrap(
      spacing: 6,
      children: [
        for (final (index, name) in names.indexed)
          IntrinsicWidth(
            child: CategoryTag(
              name: name,
              isSelected: isChosen(index),
              onTap: () => onTap(index),
            ),
          ),
      ],
    ),
  );
}

/// The photo, to point out on it what is meant.
class _Photo extends StatefulWidget {
  const _Photo(this.controller, {super.key});

  final OwnItemController controller;

  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> with SingleTickerProviderStateMixin {
  OwnItemController get _controller => widget.controller;

  /// Goes out from where somebody tapped.
  late final _ripple = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  Offset _tapped = Offset.zero;

  final _line = _Line();

  @override
  void dispose() {
    _ripple.dispose();
    _line.dispose();
    super.dispose();
  }

  /// [place] of a photo that is shown in [size], in pixels of that.
  static (double, double) _onPhoto(Offset place, Size size, ui.Image photo) => (
    place.dx / size.width * photo.width,
    place.dy / size.height * photo.height,
  );

  /// A finger that stays within this has only touched the photo.
  static const _touch = 14.0;

  Future<void> _lift(Size size, ui.Image photo) async {
    final line = _line.points;
    if (line.isEmpty) return;
    final start = line.first;
    if (line.every((place) => (place - start).distance < _touch)) {
      _line.clear();
      return _tap(start, size, photo);
    }
    await _controller.outline([
      for (final place in line) _onPhoto(place, size, photo),
    ]);
    // Another one may have been begun meanwhile.
    if (mounted && identical(line, _line.points)) _line.clear();
  }

  Future<void> _tap(Offset place, Size size, ui.Image photo) async {
    final isStill = MediaQuery.disableAnimationsOf(context);
    if (!isStill) {
      setState(() => _tapped = place);
      // It goes on for as long as the thing is looked for.
      unawaited(_ripple.repeat());
    }
    final (x, y) = _onPhoto(place, size, photo);
    await _controller.tap(x, y);
    if (mounted && !isStill && !_controller.isCutting) {
      unawaited(_ripple.forward());
    }
  }

  /// Without eyes on it the names below are the way to choose.
  Widget _asking(Widget child, Size size, ui.Image photo) => RawGestureDetector(
    excludeFromSemantics: true,
    gestures: {
      EagerPanRecognizer:
          GestureRecognizerFactoryWithHandlers<EagerPanRecognizer>(
            EagerPanRecognizer.new,
            (recognizer) => recognizer
              ..onStart = (details) {
                _line.begin(details.localPosition);
              }
              ..onUpdate = (details) {
                _line.add(details.localPosition);
              }
              ..onEnd = (_) {
                unawaited(_lift(size, photo));
              }
              ..onCancel = _line.clear,
          ),
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final photo = _controller.photo.value;
    // The buttons and the choices under it are to be in sight as well.
    final height = math.max(240.0, MediaQuery.sizeOf(context).height * .46);
    final isLooking = photo == null || _controller.isLooking.value;
    final stencil = _controller.stencil.value;
    final news = _controller.news.value;
    final choice = _controller.choice.value;
    final summary = choice?.summary ?? '';
    final hasNames = choice?.things.isNotEmpty ?? false;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height),
      child: Center(
        child: AspectRatio(
          aspectRatio: photo == null ? 1 : photo.width / photo.height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: context.colors.mutedSurface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x24141C28),
                  blurRadius: 36,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LayoutBuilder(
                builder: (context, constraints) => Stack(
                  fit: StackFit.expand,
                  children: [
                    if (photo != null)
                      Semantics(
                        image: true,
                        label: summary.isEmpty ? '고른 사진' : '고른 사진, $summary 고름',
                        // Nobody can point at what they cannot see.
                        onTapHint: hasNames || isLooking ? null : '사진 전체 고르기',
                        onTap: hasNames || isLooking
                            ? null
                            : _controller.takeAll,
                        child: IgnorePointer(
                          ignoring: isLooking,
                          child: _asking(
                            _Chosen(
                              photo: photo,
                              stencil: stencil,
                              line: _line,
                            ),
                            constraints.biggest,
                            photo,
                          ),
                        ),
                      ),
                    IgnorePointer(
                      child: AnimatedSwitcher(
                        duration:
                            DuoMotion.durationOf(context) +
                            const Duration(milliseconds: 1),
                        child: isLooking
                            ? const ColoredBox(
                                // Lights are to be seen on a white photo as
                                // well.
                                color: Color(0x40080A12),
                                child: Glints(),
                              )
                            : const SizedBox.expand(),
                      ),
                    ),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _RipplePainter(_ripple, _tapped),
                      ),
                    ),
                    if (news != null)
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: IgnorePointer(child: _News(news)),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  });
}

/// Where the finger went, for as long as nothing came of it yet.
class _Line extends ChangeNotifier {
  List<Offset> points = [];

  void begin(Offset place) {
    points = [place];
    notifyListeners();
  }

  void add(Offset place) {
    if (points.isNotEmpty && (points.last - place).distance < 2) return;
    points.add(place);
    notifyListeners();
  }

  void clear() {
    points = [];
    notifyListeners();
  }
}

/// The photo in the shade, but for what is chosen.
class _Chosen extends StatelessWidget {
  const _Chosen({
    required this.photo,
    required this.stencil,
    required this.line,
  });

  final ui.Image photo;
  final ui.Image? stencil;
  final _Line line;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      HeldImage(
        image: photo,
        builder: (context, photo) => RawImage(
          image: photo,
          fit: BoxFit.fill,
          filterQuality: FilterQuality.medium,
        ),
      ),
      if (stencil case final stencil?)
        RepaintBoundary(
          child: HeldImage(
            image: stencil,
            builder: (context, stencil) =>
                CustomPaint(painter: _LightPainter(stencil)),
          ),
        ),
      RepaintBoundary(child: CustomPaint(painter: _LinePainter(line))),
    ],
  );
}

/// Shade over all but what is chosen, and a line of light around that.
class _LightPainter extends CustomPainter {
  const _LightPainter(this.stencil);

  /// White where something is chosen.
  final ui.Image stencil;

  /// What may still be added has to be seen through it.
  static const _shade = Color(0x80080A12);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final whole = Rect.fromLTWH(
      0,
      0,
      stencil.width.toDouble(),
      stencil.height.toDouble(),
    );
    void stamp(BlendMode mode) => canvas.drawImageRect(
      stencil,
      whole,
      all,
      Paint()
        ..blendMode = mode
        ..filterQuality = FilterQuality.medium,
    );

    canvas
      ..saveLayer(all, Paint())
      ..drawRect(all, Paint()..color = _shade);
    stamp(BlendMode.dstOut);
    canvas.restore();

    final wide = math.max(2.5, size.shortestSide * .011);
    void drawRim(Paint paint) {
      canvas
        ..saveLayer(all, paint)
        ..saveLayer(
          all,
          Paint()
            ..imageFilter = ui.ImageFilter.dilate(radiusX: wide, radiusY: wide),
        );
      stamp(BlendMode.srcOver);
      canvas.restore();
      stamp(BlendMode.dstOut);
      canvas.restore();
    }

    final glow = size.shortestSide * .016;
    drawRim(
      Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: glow, sigmaY: glow),
    );
    drawRim(Paint());
  }

  @override
  bool shouldRepaint(_LightPainter oldDelegate) =>
      oldDelegate.stencil != stencil;
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.line) : super(repaint: line);

  final _Line line;

  @override
  void paint(Canvas canvas, Size size) {
    final points = line.points;
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      // Seen on a white photo as well.
      ..drawPath(
        path,
        paint
          ..color = const Color(0x5C080A12)
          ..strokeWidth = 7,
      )
      ..drawPath(
        path,
        paint
          ..color = AppColors.white
          ..strokeWidth = 4,
      );
  }

  @override
  bool shouldRepaint(_LinePainter oldDelegate) => oldDelegate.line != line;
}

class _RipplePainter extends CustomPainter {
  _RipplePainter(this.progress, this.place) : super(repaint: progress);

  final Animation<double> progress;
  final Offset place;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t == 0 || t == 1) return;
    canvas.drawCircle(
      place,
      8 + 26 * Curves.easeOut.transform(t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AppColors.white.withValues(alpha: .9 * (1 - t)),
    );
  }

  @override
  bool shouldRepaint(_RipplePainter oldDelegate) => oldDelegate.place != place;
}

/// What came of the last tap or line, on the photo where somebody looks.
class _News extends StatelessWidget {
  const _News(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        decoration: BoxDecoration(
          color: const Color(0xD9080A12),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          AppUtils.keepWords(text),
          semanticsLabel: text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.white,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.4,
          ),
        ),
      ),
    ),
  );
}
