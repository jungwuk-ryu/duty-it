import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:duty_it/app/modules/decor/widgets/bag/sticker_bag_view.dart';
import 'package:duty_it/app/modules/decor/widgets/paper_ground.dart';
import 'package:duty_it/app/modules/decor/widgets/pixel_scene_view.dart';
import 'package:duty_it/app/modules/decor/widgets/tape_strip.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/tap_scale.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Lays a calendar on the paper somebody chose, with the month's title taped
/// on top of it. Everything on it is written in the inks of the paper.
///
/// The calendar keeps its place in the tree with and without one, so that its
/// pages stay where they are.
class CalendarPaper extends StatelessWidget {
  const CalendarPaper({super.key, required this.child});

  final Widget child;

  /// From the sides of the page, as the cards above and below.
  static const side = 12.0;

  /// The days of a month from the sides of the page.
  static double marginOf(BuildContext context) =>
      _PaperScope.isOn(context) ? 20 : side;

  /// What is on the calendar's sides already takes a little more on a paper.
  static double insetOf(BuildContext context) =>
      _PaperScope.isOn(context) ? 4 : 0;

  static bool isUnder(BuildContext context) => _PaperScope.isOn(context);

  /// Of the paper, around the calendar.
  static const _top = 10.0;
  static const _bottom = 8.0;

  /// The paper comes a little closer to what is above it than the calendar.
  static const _lift = 4.0;

  /// How far the title reaches onto the paper.
  static const _overlap = 7.0;

  /// How high the foot of a paper [width] wide is that shows its ground alone.
  static double groundHeight(
    BuildContext context,
    PaperLook? look,
    double width,
  ) => switch (look) {
    PaperLook(scene: _?) => PixelSceneView.clearHeight(context, width),
    PaperLook(goods: _?) => StickerBagView.clearHeight(width),
    _ => 0,
  };

  /// What the month's title and its paper take above and below a calendar on a
  /// page that is so wide. Read it where changes are listened to.
  static double Function(double width) roomAround(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null || !decor.isShown) return (_) => 0;
    final month = decor.month;
    final hasTitle = decor.decor.titleOf(month) != null;
    final look = PaperLook.of(
      decor.decor,
      month: month,
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
    final title = hasTitle ? MonthTitleTape.heightOf(context) : 0.0;
    if (look == null) return (_) => hasTitle ? title + 2 : 0;
    final paper = (hasTitle ? title - _overlap : 0) - _lift + _top + _bottom;
    return (width) => paper + groundHeight(context, look, width - 2 * side);
  }

  @override
  Widget build(BuildContext context) {
    final decor = DecorController.current;
    if (decor == null) return child;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Obx(() {
      final isShown = decor.isShown;
      final month = decor.month;
      final look = isShown
          ? PaperLook.of(decor.decor, month: month, isDark: isDark)
          : null;
      final title = isShown ? decor.decor.titleOf(month) : null;
      final duration = DuoMotion.durationOf(context);
      final titleHeight = MonthTitleTape.heightOf(context);
      // Where the paper begins, or would.
      final top = title == null ? -_lift : titleHeight - _lift - _overlap;
      return _PaperScope(
        isOn: look != null,
        child: Theme(
          data: look?.theme ?? Theme.of(context),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedPositioned(
                duration: duration,
                curve: DuoMotion.curve,
                left: side,
                right: side,
                top: top,
                bottom: 0,
                child: AnimatedSwitcher(
                  duration: duration,
                  child: look == null
                      ? const SizedBox.expand()
                      : PaperCard(
                          // The scenes change into each other by themselves.
                          key: ValueKey(look.paper ?? (look.scene == null)),
                          look: look,
                          child: PaperFill(
                            look,
                            moves: decor.book.scenesMove.value,
                            isNew: decor.isOn.value,
                          ),
                        ),
                ),
              ),
              LayoutBuilder(
                builder: (context, constraints) => AnimatedPadding(
                  duration: duration,
                  curve: DuoMotion.curve,
                  padding: look != null
                      ? EdgeInsets.only(
                          top: top + _top,
                          bottom:
                              _bottom +
                              groundHeight(
                                context,
                                look,
                                constraints.maxWidth - 2 * side,
                              ),
                        )
                      : title != null
                      ? EdgeInsets.only(top: titleHeight + 2)
                      : EdgeInsets.zero,
                  child: Material(
                    type: MaterialType.transparency,
                    child: child,
                  ),
                ),
              ),
              if (title != null)
                Positioned(
                  key: const ValueKey('title'),
                  left: side + 12,
                  right: side + 12,
                  top: -_lift,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: MonthTitleTape(
                      title,
                      isNight: look?.inks.isNight,
                      onTap: decor.chooseTitle,
                    ),
                  ),
                ),
              if (look?.hasGround ?? false)
                Positioned(
                  key: const ValueKey('motion'),
                  right: side + 5,
                  bottom: 5,
                  child: SceneMotionButton(
                    isOn: decor.book.scenesMove.value,
                    onTap: () =>
                        decor.book.saveScenesMove(!decor.book.scenesMove.value),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }
}

/// Tells the parts of the calendar whether they lie on a paper.
class _PaperScope extends InheritedWidget {
  const _PaperScope({required this._isOn, required super.child});

  final bool _isOn;

  static bool isOn(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PaperScope>()?._isOn ?? false;

  @override
  bool updateShouldNotify(_PaperScope oldWidget) => oldWidget._isOn != _isOn;
}

/// What moves sideways comes and goes at the sides of the paper, where there
/// is one. Above and below, what stands on it may reach over.
class PaperEdges extends CustomClipper<Rect> {
  const PaperEdges({required this.isUnder});

  static const _over = 80.0;

  /// Whether there is a paper under it.
  final bool isUnder;

  @override
  Rect getClip(Size size) {
    final side = isUnder ? CalendarPaper.side : -_over;
    return Rect.fromLTRB(side, -_over, size.width - side, size.height + _over);
  }

  @override
  bool shouldReclip(PaperEdges oldClipper) => oldClipper.isUnder != isUnder;
}

/// Comes a little further in on a paper, from its edges.
class PaperInset extends StatelessWidget {
  const PaperInset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: CalendarPaper.insetOf(context)),
    child: child,
  );
}

/// The shape of a paper that lies on the page, around what is on it.
class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.look, required this.child});

  static const _radius = BorderRadius.all(Radius.circular(26));

  final PaperLook look;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: _radius,
        boxShadow: [
          BoxShadow(
            color: Color(0x80000000),
            blurRadius: 30,
            offset: Offset(0, 16),
            spreadRadius: -24,
          ),
        ],
      ),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: _radius,
          border: Border.all(color: look.inks.line),
        ),
        child: ClipRRect(borderRadius: _radius, child: child),
      ),
    );
  }
}

/// What a paper has on it, edge to edge.
class PaperFill extends StatelessWidget {
  const PaperFill(
    this.look, {
    super.key,
    required this.moves,
    this.isNew = false,
  });

  final PaperLook look;

  /// Whether what lives in a scene does.
  final bool moves;

  /// Whether somebody lays the calendar on it right now.
  final bool isNew;

  @override
  Widget build(BuildContext context) => switch (look) {
    PaperLook(:final scene?) => PixelSceneView(
      scene: scene,
      isNight: look.inks.isNight,
      moves: moves,
    ),
    PaperLook(:final goods?) => StickerBagView(
      goods: goods,
      isNight: look.inks.isNight,
      moves: moves,
      pours: isNew,
    ),
    _ => CustomPaint(
      painter: PaperPainter(look.paper!, isNight: look.inks.isNight),
      child: const SizedBox.expand(),
    ),
  };
}

/// What somebody calls the month, on a strip of tape. A tap changes it.
class MonthTitleTape extends StatelessWidget {
  const MonthTitleTape(
    this.title, {
    super.key,
    this.isNight,
    required this.onTap,
  });

  final MonthTitle title;
  final bool? isNight;
  final VoidCallback onTap;

  static double _scaleOf(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(16) / 16).clamp(1.0, 1.5);

  static double heightOf(BuildContext context) => 35 * _scaleOf(context);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '이달 제목, ${title.text}',
    onTapHint: '고치기',
    onTap: onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: TapScale(
        child: TapeStrip.title(
          pattern: title.pattern,
          text: title.text,
          height: heightOf(context),
          fontSize: 16 * _scaleOf(context),
          isNight: isNight,
        ),
      ),
    ),
  );
}

/// Holds the scene still, or lets it go on.
class SceneMotionButton extends StatelessWidget {
  const SceneMotionButton({super.key, required this.isOn, required this.onTap});

  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: isOn ? '배경 움직임 멈추기' : '배경 움직이기',
    excludeSemantics: true,
    onTap: onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: const Color(0x9910121C),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0x29FFFFFF)),
            ),
            child: Icon(
              isOn ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: 16,
              color: AppColors.white,
            ),
          ),
        ),
      ),
    ),
  );
}
