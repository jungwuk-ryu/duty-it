import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A cell of [JoinedCells] and where it is on the grid.
class JoinedCell<T> {
  const JoinedCell({
    required this.value,
    required this.label,
    required this.column,
    this.row = 0,
    this.caption,
    this.ink,
    this.spoken,
  });

  final T value;
  final String label;
  final int column;
  final int row;

  /// A smaller line above [label], which either every cell has or none.
  final String? caption;

  /// The color of the words while the cell is not picked.
  final Color? ink;

  /// What a screen reader says in place of [label].
  final String? spoken;
}

/// Cells to fill in as on a duty roster, any number of them. Filled ones next
/// to each other run together into one shape with one outline, the way an area
/// is marked on a map.
class JoinedCells<T> extends StatefulWidget {
  const JoinedCells({
    super.key,
    required this.cells,
    required this.picked,
    required this.onTap,
    this.apartRows = const {},
  });

  final List<JoinedCell<T>> cells;
  final Set<T> picked;
  final ValueChanged<T> onTap;

  /// Rows farther from the one above, which nothing runs across to.
  final Set<int> apartRows;

  static const double _gap = 5;
  static const double _apartGap = 12;
  static const double _radius = 12;
  static const double _outline = 1.5;
  static const double _fontSize = 14.5;
  static const double _captionSize = 11.5;
  static const double _labelInset = 3;

  /// The narrowest cell a finger still finds.
  static const double _minWidth = 48;

  /// How wide [columns] cells are together, with labels up to [ems] wide.
  static double widthFor(
    BuildContext context, {
    required int columns,
    required double ems,
  }) {
    final label = MediaQuery.textScalerOf(context).scale(_fontSize) * ems;
    return math.max(_minWidth, label + _labelInset * 2) * columns +
        _gap * (columns - 1);
  }

  static double _heightOf(BuildContext context, {required bool hasCaptions}) {
    final scaler = MediaQuery.textScalerOf(context);
    final caption = hasCaptions ? scaler.scale(_captionSize) * 1.3 : 0.0;
    return math.max(
      hasCaptions ? 58 : 53,
      scaler.scale(_fontSize) * 1.3 + caption + 16,
    );
  }

  @override
  State<JoinedCells<T>> createState() => _JoinedCellsState<T>();
}

class _JoinedCellsState<T> extends State<JoinedCells<T>>
    with SingleTickerProviderStateMixin {
  late final _filling = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  // A copy, since the caller may go on changing the set it gave.
  late Set<T> _picked = {...widget.picked};

  /// How full each cell was when [_picked] last changed.
  late Map<T, double> _before = _levels();

  Map<T, double> _levels() => {
    for (final cell in widget.cells) cell.value: _levelOf(cell.value),
  };

  double _levelOf(T value) {
    final full = _picked.contains(value) ? 1.0 : 0.0;
    if (_filling.value == 1) return full;
    final from = _before[value] ?? full;
    return from + (full - from) * Curves.easeOutCubic.transform(_filling.value);
  }

  @override
  void didUpdateWidget(JoinedCells<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (setEquals(_picked, widget.picked)) return;
    _before = _levels();
    _picked = {...widget.picked};
    if (DuoMotion.durationOf(context) == Duration.zero) {
      _filling.value = 1;
    } else {
      _filling.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _filling.dispose();
    super.dispose();
  }

  void _tap(T value) {
    HapticFeedback.selectionClick();
    widget.onTap(value);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final colors = context.colors;
      final grid = _Grid(
        places: [for (final cell in widget.cells) (cell.column, cell.row)],
        width: constraints.maxWidth,
        cellHeight: JoinedCells._heightOf(
          context,
          hasCaptions: widget.cells.any((cell) => cell.caption != null),
        ),
        apartRows: widget.apartRows,
      );
      // On its own, so that it is read row by row whatever is beside it.
      return Semantics(
        container: true,
        explicitChildNodes: true,
        child: SizedBox(
          height: grid.height,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _CellsPainter(
                    grid: grid,
                    levelOf: (index) => _levelOf(widget.cells[index].value),
                    empty: colors.mutedSurface,
                    filled: colors.accentSurface,
                    outline: colors.accent,
                    repaint: _filling,
                  ),
                ),
              ),
              Positioned.fill(
                // Its own ink layer, so a pressed cell shows above its color.
                child: Material(
                  type: MaterialType.transparency,
                  child: Stack(
                    children: [
                      for (final (index, cell) in widget.cells.indexed)
                        Positioned.fromRect(
                          rect: grid.reachOf(index),
                          child: _CellLabel(
                            cell: cell,
                            isPicked: _picked.contains(cell.value),
                            margin: grid.marginOf(index),
                            onTap: () => _tap(cell.value),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _CellLabel extends StatelessWidget {
  const _CellLabel({
    required this.cell,
    required this.isPicked,
    required this.margin,
    required this.onTap,
  });

  final JoinedCell<Object?> cell;
  final bool isPicked;

  /// How far a tap beside the cell still reaches it.
  final EdgeInsets margin;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final ink = isPicked ? colors.accent : cell.ink ?? colors.text;
    final label = Text(
      cell.label,
      maxLines: 1,
      style: TextStyle(
        color: ink,
        fontSize: JoinedCells._fontSize,
        fontWeight: isPicked ? FontWeight.w700 : FontWeight.w500,
        letterSpacing: -.3,
        height: 1.3,
      ),
    );
    return Semantics(
      label: cell.spoken ?? cell.label,
      button: true,
      selected: isPicked,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: margin,
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(JoinedCells._radius),
            ),
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .05),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JoinedCells._labelInset,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: switch (cell.caption) {
                    null => label,
                    final caption => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          caption,
                          maxLines: 1,
                          style: TextStyle(
                            color: isPicked
                                ? colors.accent
                                : cell.ink ?? colors.secondaryText,
                            fontSize: JoinedCells._captionSize,
                            height: 1.3,
                          ),
                        ),
                        label,
                      ],
                    ),
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Where the cells are, and which of them are next to each other.
class _Grid {
  _Grid({
    required List<(int, int)> places,
    required double width,
    required double cellHeight,
    required Set<int> apartRows,
  }) {
    final columns = places.map((place) => place.$1).reduce(math.max) + 1;
    final rows = places.map((place) => place.$2).reduce(math.max) + 1;
    final cellWidth = (width - JoinedCells._gap * (columns - 1)) / columns;
    final tops = <double>[];
    var bottom = 0.0;
    for (var row = 0; row < rows; row++) {
      final top = row == 0
          ? 0.0
          : bottom +
                (apartRows.contains(row)
                    ? JoinedCells._apartGap
                    : JoinedCells._gap);
      tops.add(top);
      bottom = top + cellHeight;
    }
    height = bottom;
    _bounds = Rect.fromLTWH(0, 0, width, height);
    cells = [
      for (final (column, row) in places)
        Rect.fromLTWH(
          column * (cellWidth + JoinedCells._gap),
          tops[row],
          cellWidth,
          cellHeight,
        ),
    ];

    final at = {for (final (index, place) in places.indexed) place: index};
    for (final (column, row) in places) {
      final here = at[(column, row)]!;
      final right = at[(column + 1, row)];
      final below = apartRows.contains(row + 1) ? null : at[(column, row + 1)];
      if (right != null) neighbors.add((here, right));
      if (below != null) neighbors.add((here, below));
      final across = at[(column + 1, row + 1)];
      if (right != null && below != null && across != null) {
        corners.add([here, right, below, across]);
      }
    }
  }

  late final List<Rect> cells;
  late final double height;
  late final Rect _bounds;

  /// The cell with its half of the gaps around it, where a tap is for it too:
  /// seven in a row are narrow on a small phone.
  Rect reachOf(int index) =>
      cells[index].inflate(JoinedCells._gap / 2).intersect(_bounds);

  EdgeInsets marginOf(int index) {
    final cell = cells[index];
    final reach = reachOf(index);
    return EdgeInsets.fromLTRB(
      cell.left - reach.left,
      cell.top - reach.top,
      reach.right - cell.right,
      reach.bottom - cell.bottom,
    );
  }

  /// Cells side by side or one above the other, the left or upper one first.
  final List<(int, int)> neighbors = [];

  /// Four cells around the end of the gaps between them.
  final List<List<int>> corners = [];
}

class _CellsPainter extends CustomPainter {
  _CellsPainter({
    required this.grid,
    required this.levelOf,
    required this.empty,
    required this.filled,
    required this.outline,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final _Grid grid;

  /// How full a cell is, from 0 to 1.
  final double Function(int index) levelOf;
  final Color empty;
  final Color filled;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final levels = [for (var i = 0; i < grid.cells.length; i++) levelOf(i)];
    // The outline is what sticks out from under the fills, so it only shows
    // around cells that have run together, not between them.
    _paintLayer(canvas, levels, outline, spread: JoinedCells._outline);
    _paintLayer(canvas, levels, filled);
  }

  /// Everything full is painted as one shape, which has no seams.
  void _paintLayer(
    Canvas canvas,
    List<double> levels,
    Color color, {
    double spread = 0,
  }) {
    final cells = grid.cells;
    final whole = Path();
    for (final (index, level) in levels.indexed) {
      if (level == 0 && spread > 0) continue;
      final shape = RRect.fromRectAndRadius(
        cells[index],
        const Radius.circular(JoinedCells._radius),
      ).inflate(spread * level);
      if (level == 1) {
        whole.addRRect(shape);
      } else {
        canvas.drawRRect(
          shape,
          Paint()..color = Color.lerp(empty, color, level)!,
        );
      }
    }
    for (final (first, second) in grid.neighbors) {
      final level = math.min(levels[first], levels[second]);
      if (level == 0) continue;
      final bridge = _bridge(cells[first], cells[second], level);
      if (level == 1) {
        whole.addRect(bridge.inflate(spread));
      } else {
        canvas.drawRect(bridge.inflate(spread), Paint()..color = color);
      }
    }
    for (final around in grid.corners) {
      if (around.any((index) => levels[index] < 1)) continue;
      whole.addRect(
        Rect.fromPoints(
          cells[around.first].bottomRight,
          cells[around.last].topLeft,
        ).inflate(JoinedCells._radius),
      );
    }
    canvas.drawPath(whole, Paint()..color = color);
  }

  /// What fills the gap between two cells, wider the fuller they are, and
  /// reaches past their rounded corners.
  static Rect _bridge(Rect first, Rect second, double level) {
    const reach = JoinedCells._radius;
    if (first.top == second.top) {
      final inset = first.height * (1 - level) / 2;
      return Rect.fromLTRB(
        first.right - reach,
        first.top + inset,
        second.left + reach,
        first.bottom - inset,
      );
    }
    final inset = first.width * (1 - level) / 2;
    return Rect.fromLTRB(
      first.left + inset,
      first.bottom - reach,
      first.right - inset,
      second.top + reach,
    );
  }

  @override
  bool shouldRepaint(_CellsPainter oldDelegate) => true;
}
