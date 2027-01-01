import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/widgets/adaptive_layout.dart';
import 'package:duty_it/app/widgets/duit_detail_scaffold.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Each picture in turn, and what is found on it as soon as it is.
class ImportReading extends StatelessWidget {
  const ImportReading({super.key, required this.controller});

  final DutyImportController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final pictures = controller.pictures;
    final index = controller.shown.value;
    // On its way out nothing is left to show.
    if (index >= pictures.length) {
      return DuitDetailScaffold(
        title: const SizedBox.shrink(),
        onBack: controller.back,
        body: const SizedBox.expand(),
      );
    }
    final ImportPicture(:image, :reading) = pictures[index];
    final isRevealed = controller.isRevealed.value;
    final isRoster = controller.source == ImportSource.photo;
    return ReadingPage(
      title: isRoster ? '근무표 읽는 중' : '캡처 읽는 중',
      message: isRevealed
          ? _outcome(reading, isRoster: isRoster)
          : pictures.length > 1
          ? '${pictures.length}장 중 ${index + 1}장째예요'
          : isRoster
          ? '표의 칸과 날짜를 맞추고 있어요'
          : '날짜와 표시를 찾고 있어요',
      picture: AnimatedSwitcher(
        duration: DuoMotion.durationOf(context),
        child: PictureInReading(
          key: ValueKey(index),
          image: image,
          reading: reading,
          // As pictures of its kind mostly are.
          usualRatio: isRoster ? 4 / 3 : 9 / 19,
          isRevealed: isRevealed,
          duration: controller.revealTime,
        ),
      ),
      progress: pictures.length < 2
          ? null
          : _Progress(pictures: pictures, index: index, isRevealed: isRevealed),
      promise:
          '이 기기 안에서 읽어요. '
          '${isRoster ? '사진은' : '그림은'} 어디에도 보내지 않아요',
      onBack: controller.back,
    );
  });

  static String _outcome(CaptureReading? reading, {required bool isRoster}) {
    if (reading == null || reading.months.isEmpty) {
      return isRoster ? '이 사진에선 근무표를 못 찾았어요' : '이 그림에선 달력을 못 찾았어요';
    }
    final month = reading.months.first;
    final read = reading.days.where((day) => day.mark != null).length;
    // A month that is only a guess is asked for later.
    final name = reading.isMonthWritten
        ? '${month.year}년 ${month.month}월'
        : '달력';
    return '$name · ${reading.length}칸 중 $read칸을 읽었어요';
  }
}

/// A picture that is being read, between what is done with it and where that
/// happens.
class ReadingPage extends StatelessWidget {
  const ReadingPage({
    super.key,
    required this.title,
    required this.message,
    required this.picture,
    this.progress,
    required this.promise,
    required this.onBack,
  });

  final String title;

  /// How far it is.
  final String message;
  final Widget picture;

  /// Which of several pictures it is.
  final Widget? progress;

  /// What becomes of the picture.
  final String promise;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => DuitDetailScaffold(
    title: const SizedBox.shrink(),
    onBack: onBack,
    body: DisplayFeatureSubScreen(
      child: SafeArea(
        child: AdaptiveContent(
          maxWidth: 720,
          avoidFold: false,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Large text leaves room for the picture and what it says alone.
              final isTight =
                  constraints.maxHeight <
                  MediaQuery.textScalerOf(context).scale(480);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
                    child: _Heading(title, message: message),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: picture,
                    ),
                  ),
                  if (isTight)
                    const SizedBox(height: 16)
                  else ...[
                    ?progress,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
                      child: Text(
                        AppUtils.keepWords(promise),
                        semanticsLabel: promise,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 13.5,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, {required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              color: colors.text,
              fontSize: 25,
              fontWeight: FontWeight.w800,
              letterSpacing: -.7,
              height: 1.35,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(
            message,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 15,
              height: 1.5,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// A bar for each picture, in what became of it.
class _Progress extends StatelessWidget {
  const _Progress({
    required this.pictures,
    required this.index,
    required this.isRevealed,
  });

  final List<ImportPicture> pictures;
  final int index;
  final bool isRevealed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 6,
          children: [
            for (final (place, picture) in pictures.indexed)
              Flexible(
                child: AnimatedContainer(
                  duration: DuoMotion.durationOf(context),
                  constraints: const BoxConstraints(maxWidth: 26),
                  height: 5,
                  decoration: BoxDecoration(
                    color: place < index || place == index && isRevealed
                        ? picture.reading == null
                              ? duty.warn
                              : duty.ok
                        : place == index
                        ? colors.text
                        : colors.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A picture with a light going over it for as long as it is read, and then
/// with what was found on it.
class PictureInReading extends StatefulWidget {
  const PictureInReading({
    super.key,
    required this.image,
    this.reading,
    required this.usualRatio,
    this.isRevealed = false,
    this.duration = Duration.zero,
  });

  /// Null until it is open.
  final ui.Image? image;

  /// Null where nothing was found.
  final CaptureReading? reading;

  /// The shape it is shown in until it is open.
  final double usualRatio;

  /// Whether it was read, and how long that takes to show.
  final bool isRevealed;
  final Duration duration;

  @override
  State<PictureInReading> createState() => _PictureInReadingState();
}

class _PictureInReadingState extends State<PictureInReading>
    with TickerProviderStateMixin {
  /// Goes over the picture for as long as it is read.
  late final _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _reveal = AnimationController(
    vsync: this,
    duration: widget.duration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(PictureInReading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isRevealed != widget.isRevealed) _follow();
  }

  void _follow() {
    final isStill = DuoMotion.durationOf(context) == Duration.zero;
    if (widget.isRevealed) {
      _scan.stop();
      if (isStill) {
        _reveal.value = 1;
      } else if (_reveal.value == 0) {
        _reveal.forward();
      }
    } else if (!isStill && !_scan.isAnimating) {
      _scan.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final PictureInReading(:image, :reading) = widget;
    final colors = context.colors;
    return Center(
      child: AspectRatio(
        aspectRatio: image == null
            ? widget.usualRatio
            : image.width / image.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.mutedSurface,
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
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (image != null)
                  HeldImage(
                    image: image,
                    builder: (context, image) => RawImage(
                      image: image,
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                if (widget.isRevealed)
                  if (reading != null)
                    CustomPaint(painter: _FoundPainter(reading, _reveal))
                  else
                    ColoredBox(color: colors.canvas.withValues(alpha: .55))
                else
                  CustomPaint(painter: _ScanPainter(_scan, AppColors.main)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A line that goes down the picture and up again, with its light behind it.
class _ScanPainter extends CustomPainter {
  _ScanPainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress.value == 0) return;
    final y = Curves.easeInOut.transform(progress.value) * size.height;
    final light = Rect.fromLTWH(
      0,
      y - size.height * .22,
      size.width,
      0,
    ).expandToInclude(Rect.fromLTWH(0, y, size.width, 0));
    canvas
      ..drawRect(
        light,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [color.withValues(alpha: 0), color.withValues(alpha: .2)],
          ).createShader(light),
      )
      ..drawRect(
        Rect.fromLTWH(0, y - 1, size.width, 2),
        Paint()..color = color,
      );
  }

  @override
  bool shouldRepaint(_ScanPainter oldDelegate) => false;
}

/// What was read, day by day.
class _FoundPainter extends CustomPainter {
  _FoundPainter(this.reading, this.progress) : super(repaint: progress);

  final CaptureReading reading;
  final Animation<double> progress;

  /// On pictures of any color, light or dark.
  static const _found = Color(0xFF0FA67E);
  static const _unsure = Color(0xFFE8930C);
  static const _nothing = Color(0xFF8B93A1);

  /// The part of the time each day takes to show.
  static const _each = .4;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / CaptureImage.captureWidth;
    canvas.scale(unit);
    final last = math.max(1, reading.days.length - 1);
    for (final (index, day) in reading.days.indexed) {
      final t = ((progress.value - (1 - _each) * index / last) / _each).clamp(
        0.0,
        1.0,
      );
      if (t == 0) continue;
      final box = day.box;
      final cell = day.cell.box;
      final isRead = day.mark != null && box != null;
      final area = isRead
          ? Rect.fromLTRB(
              box.left - 5,
              box.top - 5,
              box.right + 5,
              box.bottom + 5,
            )
          : Rect.fromLTRB(
              cell.left + 9,
              cell.top + 4,
              cell.right - 9,
              cell.top + cell.height * .74,
            );
      final color = day.isUnsure
          ? _unsure
          : isRead
          ? _found
          : _nothing;
      final scale = .6 + .4 * Curves.easeOutBack.transform(t);
      final place = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: area.center,
          width: area.width * scale,
          height: area.height * scale,
        ),
        const Radius.circular(15),
      );
      if (isRead) {
        canvas.drawRRect(
          place,
          Paint()..color = color.withValues(alpha: .13 * t),
        );
      }
      canvas.drawRRect(
        place,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = isRead || day.isUnsure ? 5 : 3
          ..color = color.withValues(
            alpha: (isRead || day.isUnsure ? 1 : .45) * t,
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_FoundPainter oldDelegate) =>
      reading != oldDelegate.reading;
}
