import 'dart:math' as math;
import 'dart:ui' show SemanticsRole;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duit_glass.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:flutter/material.dart';

/// One place in a [MainTabBar].
class MainTab {
  const MainTab({required this.label, required this.icon});

  final String label;

  /// Of [LineIcons].
  final Path icon;
}

final mainTabs = [
  MainTab(label: '행사', icon: LineIcons.paper),
  MainTab(label: '채용', icon: LineIcons.briefcase),
  MainTab(label: '북마크', icon: LineIcons.bookmark),
  MainTab(label: '캘린더', icon: LineIcons.calendar),
];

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

  /// How high a horizontal bar is, and the round buttons beside it.
  static const extent = 64.0;

  /// Between the bar and a button beside it.
  static const gap = 8.0;

  static const _inset = 4.0;

  /// Between two groups, with their line in the middle.
  static const _groupGap = 9.0;

  /// How high a vertical bar of [count] tabs is.
  static double heightOf(
    BuildContext context,
    int count, {
    bool isGrouped = false,
  }) => _slotOf(context) * count + (isGrouped ? _groupGap : 0) + 2 * _inset;

  static double _slotOf(BuildContext context) => math.max(
    64,
    24 + 1 + MediaQuery.textScalerOf(context).scale(11) * 1.2 + 16,
  );

  @override
  State<MainTabBar> createState() => _MainTabBarState();
}

class _MainTabBarState extends State<MainTabBar>
    with SingleTickerProviderStateMixin {
  int? _pressed;
  double? _dragPosition;

  /// The tabs of another place rise into the bar one after the other.
  late final AnimationController _arrival = AnimationController(
    vsync: this,
    duration: _rise + _stagger * 3,
    value: 1,
  );

  static const _rise = Duration(milliseconds: 420);
  static const _stagger = Duration(milliseconds: 50);

  int get _count => widget.tabs.length;

  double get _gap => widget.secondGroup == null ? 0 : MainTabBar._groupGap;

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
    if (oldWidget.axis == widget.axis &&
        oldWidget.tabs.first.label != widget.tabs.first.label &&
        DuoMotion.durationOf(context) > Duration.zero) {
      _arrival.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _arrival.dispose();
    super.dispose();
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
        radius: MainTabBar.extent / 2,
        child: Padding(
          padding: const EdgeInsets.all(MainTabBar._inset),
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
    return SizedBox(
      height: MainTabBar.heightOf(
        context,
        _count,
        isGrouped: widget.secondGroup != null,
      ),
      child: bar,
    );
  }

  /// How large what is touched is.
  static const _held = .96;

  static Color _selected(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isStrong = MediaQuery.highContrastOf(context);
    return isDark
        ? Color.fromRGBO(255, 255, 255, isStrong ? .2 : .1)
        : Color.fromRGBO(21, 23, 28, isStrong ? .14 : .07);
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
          scale: touching && feedback != Duration.zero ? _held : 1,
          duration: feedback,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _selected(context),
              borderRadius: BorderRadius.circular(
                MainTabBar.extent / 2 - MainTabBar._inset,
              ),
            ),
            child: const SizedBox.expand(),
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
            minHeight: widget.axis == Axis.vertical
                ? 64
                : MainTabBar.extent - 2 * MainTabBar._inset,
          ),
          child: _Rising(
            arrival: CurvedAnimation(
              parent: _arrival,
              curve: Interval(
                (_stagger * i).inMilliseconds /
                    _arrival.duration!.inMilliseconds,
                math.min(
                  1,
                  (_stagger * i + _rise).inMilliseconds /
                      _arrival.duration!.inMilliseconds,
                ),
                curve: const Cubic(.2, .8, .2, 1),
              ),
            ),
            child: AnimatedScale(
              duration: feedback,
              scale: lifted && feedback != Duration.zero ? _held : 1,
              child: TweenAnimationBuilder<Color?>(
                duration: feedback,
                tween: ColorTween(
                  end: active
                      ? context.colors.text
                      : context.colors.secondaryText,
                ),
                builder: (context, color, _) => Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 1,
                  children: [
                    LineIcon(
                      widget.tabs[i].icon,
                      color: color,
                      width: active ? 2.1 : 1.8,
                    ),
                    Text(
                      widget.tabs[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Comes up to its place, a little smaller at first. It is there in full from
/// the start: a page that takes long to draw would hold an empty bar.
class _Rising extends AnimatedWidget {
  const _Rising({required Animation<double> arrival, required this.child})
    : super(listenable: arrival);

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final way = (listenable as Animation<double>).value;
    return Transform.translate(
      offset: Offset(0, 8 * (1 - way)),
      child: Transform.scale(scale: .9 + .1 * way, child: child),
    );
  }
}

/// Sets one group of tabs apart from the next.
class _GroupLine extends StatelessWidget {
  const _GroupLine();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: MainTabBar._groupGap,
    child: Center(
      child: Container(
        height: 1,
        margin: const EdgeInsets.symmetric(horizontal: 12),
        color: context.colors.text.withValues(alpha: .12),
      ),
    ),
  );
}
