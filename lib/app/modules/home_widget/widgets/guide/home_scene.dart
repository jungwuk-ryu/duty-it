import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/modules/home_widget/widgets/guide/guide_phone.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:flutter/material.dart';

/// Putting a widget on a home screen, as far as it has come [at] a moment. Each
/// step takes up one.
class HomeScene extends StatelessWidget {
  const HomeScene({
    super.key,
    required this.at,
    required this.size,
    required this.isAndroid,
    required this.hasEditMenu,
    this.hasEditBrush = false,
    required this.name,
    required this.child,
  });

  final double at;
  final HomeWidgetSize size;
  final bool isAndroid;

  /// Whether the way to widgets is in a menu, and not behind a plus.
  final bool hasEditMenu;

  /// Whether that menu is behind a brush, and not behind a word.
  final bool hasEditBrush;

  /// What the widget goes by among others.
  final String name;

  /// The widget itself.
  final Widget child;

  static const _margin = 14.0;
  static const _icon = 34.0;
  static const _columns = 4;
  static const _rows = 4;
  static const _pitch = Size((216 - 2 * _margin - _icon) / 3, 48);
  static const _top = 46.0;
  static const _appCount = 7;

  static const _empty = Offset(108, 214);

  static Offset _cell(int index) => Offset(
    _margin + index % _columns * _pitch.width,
    _top + index ~/ _columns * _pitch.height,
  );

  /// How many columns and rows it takes up.
  (int, int) get _span => switch (size) {
    HomeWidgetSize.small || HomeWidgetSize.lock => (2, 2),
    HomeWidgetSize.medium => (4, 2),
    HomeWidgetSize.large => (4, 4),
  };

  Rect get _home {
    final (columns, rows) = _span;
    return Rect.fromLTWH(
      _margin,
      _top,
      (columns - 1) * _pitch.width + _icon,
      (rows - 1) * _pitch.height + _icon,
    );
  }

  /// Where the apps go once the widget is there, past the last place for those
  /// without one.
  List<int> get _left {
    final (columns, rows) = _span;
    return [
      for (var cell = 0; cell < _columns * _rows; cell++)
        if (cell % _columns >= columns || cell ~/ _columns >= rows) cell,
    ];
  }

  // Fingers touch beside the words, which are to be read.
  Offset get _edit => hasEditMenu ? const Offset(56, 36) : const Offset(36, 34);

  @override
  Widget build(BuildContext context) {
    final placed = isAndroid ? passed(at, 2.66, 2.8) : passed(at, 2.8, 2.9);
    final shrunk = isAndroid ? during(at, .74, 2.86, .1) : 0.0;
    final shakes = isAndroid ? 0.0 : during(at, .72, 2.96, .06);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: Transform.scale(
            scale: 1 - .12 * shrunk,
            alignment: const Alignment(0, -.5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: .18 * shrunk),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ..._apps(placed: placed, shakes: shakes),
                  Positioned(
                    left: 10,
                    right: 10,
                    bottom: 10 - 60 * shrunk,
                    child: Opacity(opacity: 1 - shrunk, child: const _Dock()),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (isAndroid) ..._android(context, shrunk) else ..._apple(context),
        _widget(),
        GuideFinger(at: at, moves: isAndroid ? _androidMoves : _appleMoves),
      ],
    );
  }

  List<Widget> _apps({required double placed, required double shakes}) => [
    for (var app = 0; app < _appCount; app++)
      () {
        final left = _left;
        final to = app < left.length ? _cell(left[app]) : null;
        final place = Offset.lerp(_cell(app), to ?? _cell(app), placed)!;
        return Positioned(
          left: place.dx,
          top: place.dy,
          child: Opacity(
            opacity: to == null ? 1 - placed : 1,
            child: Transform.rotate(
              angle: shakes * .045 * math.sin(at * 34 + app * 1.9),
              child: GuideIcon(index: app),
            ),
          ),
        );
      }(),
  ];

  // ---------- An iPhone ----------

  static const _menuRow = 30.0;
  static const _menuTop = 42.0;
  static const _sheetHeight = 258.0;

  List<Widget> _apple(BuildContext context) {
    final edit = during(at, .78, 1.98, .08);
    final menu = hasEditMenu ? during(at, 1.42, 1.84, .07) : 0.0;
    final sheet = math.min(passed(at, 1.9, 2.06), 1 - passed(at, 2.72, 2.82));
    final picks = passed(at, 2.3, 2.42);
    return [
      if (edit > 0)
        Positioned(
          left: 14,
          top: 13,
          child: Opacity(
            opacity: edit,
            child: Container(
              height: 23,
              width: hasEditMenu ? 46 : 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xD9FFFFFF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: hasEditMenu && !hasEditBrush
                  ? Text('편집', style: guideText(context, 11, color: _ink))
                  : Icon(
                      hasEditMenu ? Icons.brush_rounded : Icons.add_rounded,
                      size: hasEditMenu ? 13 : 16,
                      color: _ink,
                    ),
            ),
          ),
        ),
      if (menu > 0)
        Positioned(
          left: 14,
          top: _menuTop,
          child: Opacity(
            opacity: menu,
            child: Transform.scale(
              scale: .6 + .4 * menu,
              alignment: Alignment.topLeft,
              child: _Menu(isPressed: at > 1.68),
            ),
          ),
        ),
      if (sheet > 0)
        GuideSheet(
          open: sheet,
          height: _sheetHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: 1 - picks,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: GuideAppRows(pressed: at > 2.24, count: 5),
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                top: 10,
                height: 28,
                child: Opacity(opacity: 1 - picks, child: const _Search()),
              ),
              Positioned.fill(
                child: Opacity(
                  opacity: picks,
                  child: _Choice(
                    name: name,
                    size: size,
                    // Its pages are pushed along until the size comes.
                    page: _page == 0 ? 0 : _page * passed(at, 2.46, 2.56),
                    pages: _pages,
                    isPressed: at > 2.66,
                    child: child,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  static const _ink = Color(0xFF15171C);

  /// Which of its sizes it is, for one that comes in several.
  int get _page => size.index.clamp(0, 2);
  int get _pages => _page == 0 ? 1 : 3;

  List<FingerMove> get _appleMoves => [
    (from: .2, to: .82, place: _empty, down: .28, up: .8),
    (from: 1.16, to: 1.36, place: _edit, down: 1.28, up: 1.34),
    if (hasEditMenu)
      (
        from: 1.56,
        to: 1.76,
        place: const Offset(122, _menuTop + _menuRow * .7),
        down: 1.68,
        up: 1.74,
      ),
    (from: 2.14, to: 2.3, place: const Offset(128, 180), down: 2.22, up: 2.28),
    if (_page > 0) ...[
      (from: 2.42, to: 2.46, place: const Offset(150, 190), down: 2.45, up: 9),
      (from: 2.55, to: 2.57, place: const Offset(66, 190), down: 0, up: 2.56),
    ],
    (from: 2.63, to: 2.72, place: const Offset(164, 300), down: 2.66, up: 2.7),
  ];

  // ---------- An Android phone ----------

  static const _barTop = 284.0;

  List<Widget> _android(BuildContext context, double shrunk) {
    final sheet = math.min(passed(at, 1.66, 1.84), 1 - passed(at, 2.36, 2.48));
    return [
      if (shrunk > 0)
        Positioned(
          left: 0,
          right: 0,
          top: _barTop - 14 + 30 * (1 - shrunk),
          child: Opacity(
            opacity: shrunk,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final (index, (icon, label)) in const [
                  (Icons.wallpaper_rounded, '배경화면'),
                  (Icons.widgets_rounded, '위젯'),
                  (Icons.settings_rounded, '설정'),
                ].indexed)
                  _BarItem(
                    icon: icon,
                    label: label,
                    isPressed: index == 1 && at > 1.44 && at < 2,
                  ),
              ],
            ),
          ),
        ),
      if (sheet > 0)
        GuideSheet(
          open: sheet,
          height: _sheetHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 28, child: _Search()),
                const SizedBox(height: 12),
                Row(
                  spacing: 8,
                  children: [
                    const GuideAppIcon(size: 24),
                    Text('듀잇', style: guideText(context, 12)),
                  ],
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    name,
                    textAlign: TextAlign.center,
                    style: guideText(
                      context,
                      11,
                      color: context.colors.secondaryText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }

  List<FingerMove> get _androidMoves => [
    (from: .2, to: .86, place: _empty, down: .28, up: .82),
    (from: 1.3, to: 1.52, place: const Offset(128, 300), down: 1.44, up: 1.5),
    (
      from: 2.08,
      to: 2.3,
      place: _listed.bottomRight - _grip,
      down: 2.16,
      up: 9,
    ),
    (from: 2.62, to: 2.72, place: _home.bottomRight - _grip, down: 0, up: 2.66),
  ];

  static const _grip = Offset(18, 14);

  /// Where the widget is among the app's others.
  Rect get _listed => Rect.fromCenter(
    center: const Offset(108, 212),
    width: size == HomeWidgetSize.small ? 92 : 150,
    height: size == HomeWidgetSize.medium ? 74 : 104,
  );

  // ---------- The widget ----------

  Widget _widget() {
    final Rect place;
    final double shown;
    var scale = 1.0;
    if (isAndroid) {
      if (at < 1.66) return const SizedBox.shrink();
      final up = (1 - passed(at, 1.66, 1.84)) * _sheetHeight;
      place = Rect.lerp(
        _listed.translate(0, up),
        _home,
        passed(at, 2.3, 2.62),
      )!;
      shown = 1;
      // In the hand it is a little larger.
      scale = 1 + .07 * during(at, 2.2, 2.74, .06);
    } else {
      place = _home;
      shown = passed(at, 2.8, 2.86);
      scale = .6 + .4 * passed(at, 2.8, 2.94, Curves.easeOutBack);
    }
    if (shown == 0) return const SizedBox.shrink();
    return Positioned.fromRect(
      rect: place,
      child: Opacity(
        opacity: shown,
        child: Transform.scale(
          scale: scale,
          child: FittedBox(child: child),
        ),
      ),
    );
  }
}

class _Dock extends StatelessWidget {
  const _Dock();

  @override
  Widget build(BuildContext context) => Container(
    height: 50,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: const Color(0x47FFFFFF),
      borderRadius: BorderRadius.circular(21),
    ),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GuideIcon(index: 1, size: 32),
        GuideIcon(index: 3, size: 32),
        GuideIcon(index: 5, size: 32),
        GuideAppIcon(size: 32),
      ],
    ),
  );
}

class _Menu extends StatelessWidget {
  const _Menu({required this.isPressed});

  final bool isPressed;

  @override
  Widget build(BuildContext context) => Container(
    width: 124,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(15),
      boxShadow: const [BoxShadow(color: Color(0x33141C28), blurRadius: 18)],
    ),
    child: Column(
      children: [
        for (final (index, (icon, label)) in const [
          (Icons.widgets_outlined, '위젯 추가'),
          (Icons.tune_rounded, '사용자화'),
          (Icons.apps_rounded, '페이지 편집'),
        ].indexed)
          Container(
            height: HomeScene._menuRow - 2,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            decoration: BoxDecoration(
              color: index == 0 && isPressed
                  ? context.colors.mutedSurface
                  : null,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Row(
              spacing: 7,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: index == 0
                      ? context.colors.text
                      : context.colors.disabled,
                ),
                Text(
                  label,
                  style: guideText(
                    context,
                    11,
                    color: index == 0
                        ? context.colors.text
                        : context.colors.disabled,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class _Search extends StatelessWidget {
  const _Search();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: context.colors.mutedSurface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      spacing: 6,
      children: [
        Icon(Icons.search_rounded, size: 14, color: context.colors.muted),
        Text(
          '위젯 검색',
          style: guideText(
            context,
            10.5,
            color: context.colors.muted,
            weight: FontWeight.w500,
          ),
        ),
      ],
    ),
  );
}

/// The sizes of a widget side by side, and the button that adds the one in
/// front.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.name,
    required this.size,
    required this.page,
    required this.pages,
    required this.isPressed,
    required this.child,
  });

  final String name;
  final HomeWidgetSize size;

  /// The widget in the size that is wanted.
  final Widget child;
  final double page;
  final int pages;
  final bool isPressed;

  static const _shapes = [Size(82, 82), Size(164, 80), Size(118, 124)];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        const SizedBox(height: 10, width: double.infinity),
        Text(name, style: guideText(context, 13)),
        Expanded(
          child: ClipRect(
            child: Stack(
              fit: StackFit.passthrough,
              alignment: Alignment.center,
              children: [
                const SizedBox(width: double.infinity),
                for (var index = 0; index < pages; index++)
                  Transform.translate(
                    offset: Offset((index - page) * 190, 0),
                    child: Center(
                      child: SizedBox.fromSize(
                        size: _shapes[pages == 1 ? size.index % 3 : index],
                        child: pages == 1 || index == size.index
                            ? FittedBox(child: child)
                            : DecoratedBox(
                                decoration: BoxDecoration(
                                  color: colors.mutedSurface,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (pages > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 5,
            children: [
              for (var index = 0; index < pages; index++)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: index == page.round() ? colors.text : colors.border,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
        const SizedBox(height: 10),
        Container(
          width: 128,
          height: 30,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isPressed
                ? const Color(0xFF0062CC)
                : const Color(0xFF0A7AFF),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: [
              const Icon(Icons.add_rounded, size: 14, color: AppColors.white),
              Text(
                '위젯 추가',
                style: guideText(context, 11.5, color: AppColors.white),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({
    required this.icon,
    required this.label,
    required this.isPressed,
  });

  final IconData icon;
  final String label;
  final bool isPressed;

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    padding: const EdgeInsets.symmetric(vertical: 5),
    decoration: BoxDecoration(
      color: isPressed ? const Color(0x66FFFFFF) : null,
      borderRadius: BorderRadius.circular(13),
    ),
    child: Column(
      spacing: 2,
      children: [
        Icon(icon, size: 17, color: AppColors.white),
        Text(label, style: guideText(context, 9.5, color: AppColors.white)),
      ],
    ),
  );
}
