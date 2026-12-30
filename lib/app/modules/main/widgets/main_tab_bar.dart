import 'dart:ui' show SemanticsRole;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/app_asset_icon.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/gen/assets.gen.dart';
import 'package:flutter/material.dart';

/// One place in a [MainTabBar], drawn with an asset or an outline.
class MainTab {
  const MainTab({required this.label, this.icon, this.outline})
    : assert((icon == null) != (outline == null));

  final String label;
  final String? icon;

  /// Drawn as a line, in a square of [outlineExtent].
  final Path? outline;

  static const outlineExtent = 24.0;
}

final mainTabs = [
  MainTab(label: '행사', icon: Assets.icons.paper.path),
  MainTab(label: '채용', icon: Assets.icons.job.path),
  MainTab(label: '북마크', icon: Assets.icons.bookmark.path),
  MainTab(label: '캘린더', icon: Assets.icons.calendar.path),
];

class MainTabIcon extends StatelessWidget {
  const MainTabIcon({
    super.key,
    required this.tab,
    required this.color,
    this.isSelected = false,
  });

  final MainTab tab;
  final Color color;
  final bool isSelected;

  @override
  Widget build(BuildContext context) => switch (tab) {
    MainTab(:final icon?) => AppAssetIcon(asset: icon, color: color),
    MainTab(:final outline) => CustomPaint(
      size: const Size.square(MainTab.outlineExtent),
      painter: _OutlinePainter(outline!, color, isSelected ? 2.1 : 1.8),
    ),
  };
}

class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.outline, this.color, this.width);

  final Path outline;
  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    outline,
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );

  @override
  bool shouldRepaint(_OutlinePainter old) =>
      old.outline != outline || old.color != color || old.width != width;
}

class MainTabBar extends StatefulWidget {
  MainTabBar({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    this.axis = Axis.horizontal,
    List<MainTab>? tabs,
    this.secondGroup,
  }) : tabs = tabs ?? mainTabs,
       assert(secondGroup == null || axis == Axis.vertical);

  /// The app's own four, or the ones of a place inside it.
  final List<MainTab> tabs;

  /// The first tab after a line, where a vertical bar holds two groups.
  final int? secondGroup;

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Axis axis;

  @override
  State<MainTabBar> createState() => _MainTabBarState();
}

class _MainTabBarState extends State<MainTabBar> {
  int? _pressed;
  double? _dragPosition;

  int get _count => widget.tabs.length;

  /// Between two groups, with their line in the middle.
  static const _groupGap = 9.0;

  double get _gap => widget.secondGroup == null ? 0 : _groupGap;

  /// How far down a vertical bar the tab at [position] begins.
  double _topOf(int position, double slot) =>
      position * slot + (position >= (widget.secondGroup ?? _count) ? _gap : 0);

  @override
  void didUpdateWidget(MainTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.axis != widget.axis || oldWidget.tabs.length != _count) {
      _pressed = null;
      _dragPosition = null;
    }
  }

  void _clearTouch() {
    if (_pressed == null && _dragPosition == null) return;
    setState(() {
      _pressed = null;
      _dragPosition = null;
    });
  }

  void _select(int index) {
    _clearTouch();
    widget.onSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final vertical = widget.axis == Axis.vertical;
    final position =
        _dragPosition ?? (_pressed ?? widget.selectedIndex).toDouble();
    final touching = _dragPosition != null || _pressed != null;
    final duration = DuoMotion.durationOf(context);
    final feedbackDuration = duration == Duration.zero
        ? Duration.zero
        : const Duration(milliseconds: 120);
    final rtl = Directionality.of(context) == TextDirection.rtl;

    final bar = Semantics(
      role: SemanticsRole.tabBar,
      container: true,
      explicitChildNodes: true,
      child: DuitGlass(
        style: DuitGlassStyle.bar,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: LayoutBuilder(
            builder: (context, constraints) {
              double slotAt(double x) {
                final offset = rtl ? constraints.maxWidth - x : x;
                return (offset * _count / constraints.maxWidth - 0.5).clamp(
                  0.0,
                  _count - 1.0,
                );
              }

              return Listener(
                // An accepted horizontal drag also reports an end on pointer cancellation.
                onPointerCancel: (_) => _clearTouch(),
                child: GestureDetector(
                  excludeFromSemantics: true,
                  // Vertical rails remain scrollable when the keyboard reduces
                  // their height. Taps share the same lens and press feedback.
                  onHorizontalDragStart: vertical
                      ? null
                      : (e) => setState(() {
                          _pressed = null;
                          _dragPosition = slotAt(e.localPosition.dx);
                        }),
                  onHorizontalDragUpdate: vertical
                      ? null
                      : (e) => setState(() {
                          _dragPosition = slotAt(e.localPosition.dx);
                        }),
                  onHorizontalDragEnd: vertical
                      ? null
                      : (_) {
                          final index = _dragPosition?.round();
                          _clearTouch();
                          if (index != null && index != widget.selectedIndex) {
                            widget.onSelected(index);
                          }
                        },
                  onHorizontalDragCancel: vertical ? null : _clearTouch,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _selectionLens(
                          position: position,
                          height: constraints.maxHeight,
                          touching: touching,
                          travel: _dragPosition == null
                              ? duration
                              : Duration.zero,
                          feedback: feedbackDuration,
                        ),
                      ),
                      Material(
                        type: MaterialType.transparency,
                        child: Flex(
                          direction: widget.axis,
                          crossAxisAlignment: vertical
                              ? CrossAxisAlignment.stretch
                              : CrossAxisAlignment.center,
                          children: [
                            for (var i = 0; i < _count; i++) ...[
                              if (i == widget.secondGroup) const _GroupLine(),
                              Expanded(
                                child: _tab(
                                  context,
                                  i,
                                  active: i == position.round(),
                                  lifted: touching && i == position.round(),
                                  feedback: feedbackDuration,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    if (!vertical) return bar;
    // A finite height also allows this bar inside the rail's IntrinsicHeight.
    final slotHeight =
        (20 + 3 + MediaQuery.textScalerOf(context).scale(11) * 1.2 + 16).clamp(
          64.0,
          double.infinity,
        );
    return SizedBox(height: slotHeight * _count + _gap + 8, child: bar);
  }

  Widget _selectionLens({
    required double position,
    required double height,
    required bool touching,
    required Duration travel,
    required Duration feedback,
  }) {
    final vertical = widget.axis == Axis.vertical;
    final slot = (height - _gap) / _count;
    return AnimatedAlign(
      duration: travel,
      curve: Curves.easeOutCubic,
      alignment: vertical
          ? Alignment(
              0,
              2 * _topOf(position.round(), slot) / (height - slot) - 1,
            )
          : AlignmentDirectional(2 * position / (_count - 1) - 1, 0),
      child: FractionallySizedBox(
        widthFactor: vertical ? 1 : 1 / _count,
        heightFactor: vertical ? slot / height : 1,
        child: AnimatedScale(
          scale: touching && feedback != Duration.zero ? 1.035 : 1,
          duration: feedback,
          child: const DuitGlass(
            style: DuitGlassStyle.selection,
            showShadow: false,
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    int i, {
    required bool active,
    required bool lifted,
    required Duration feedback,
  }) => MergeSemantics(
    child: Semantics(
      role: SemanticsRole.tab,
      selected: i == widget.selectedIndex,
      hint: MaterialLocalizations.of(context)
          .tabLabel(tabIndex: i + 1, tabCount: _count),
      child: InkWell(
        customBorder: const StadiumBorder(),
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        onTapDown: (_) => setState(() => _pressed = i),
        onTapCancel: () => setState(() => _pressed = null),
        onTap: () => _select(i),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: widget.axis == Axis.vertical ? 64 : 48,
          ),
          child: TweenAnimationBuilder<Color?>(
            duration: feedback,
            tween: ColorTween(
              end: active
                  ? (Theme.of(context).brightness == Brightness.dark
                        ? context.colors.accent
                        : const Color(0xFFA63129))
                  : context.colors.secondaryText,
            ),
            builder: (context, color, _) => Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  duration: feedback,
                  scale: lifted && feedback != Duration.zero ? 1.1 : 1,
                  child: MainTabIcon(
                    tab: widget.tabs[i],
                    color: color ?? context.colors.secondaryText,
                    isSelected: active,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  widget.tabs[i].label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Sets one group of tabs apart from the next.
class _GroupLine extends StatelessWidget {
  const _GroupLine();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: _MainTabBarState._groupGap,
    child: Center(
      child: Container(
        height: 1,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        color: context.colors.text.withValues(alpha: .12),
      ),
    ),
  );
}
