import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One upright bar of [RecordColumns].
class RecordColumn {
  const RecordColumn({
    required this.label,
    required this.value,
    required this.spoken,
    this.text,
  });

  final String label;

  /// Null leaves the place empty. One below zero hangs from the line.
  final double? value;

  /// At the end of the bar, for those worth naming.
  final String? text;

  /// The whole of it in words, once it is tapped.
  final String spoken;
}

/// Upright bars from a line, up for more and down for less. A tapped one says
/// what it is under them.
class RecordColumns extends StatefulWidget {
  const RecordColumns({
    super.key,
    required this.columns,
    required this.hint,
    required this.color,
    this.below,
    this.extent = 56,
  });

  final List<RecordColumn> columns;

  /// Stands under the bars until one is tapped.
  final String hint;
  final Color color;

  /// Of bars that hang down.
  final Color? below;

  /// How far the longest bar reaches.
  final double extent;

  @override
  State<RecordColumns> createState() => _RecordColumnsState();
}

class _RecordColumnsState extends State<RecordColumns> {
  int? _picked;

  @override
  void didUpdateWidget(RecordColumns oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.columns.length != widget.columns.length) _picked = null;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final values = [for (final column in widget.columns) ?column.value];
    final up = values.fold(0.0, math.max);
    final down = -values.fold(0.0, math.min);
    final longest = math.max(up, down);
    final unit = longest == 0 ? 0.0 : widget.extent / longest;
    final textRoom = MediaQuery.textScalerOf(context).scale(18);
    final above = up * unit + textRoom;
    final under = down == 0 ? 0.0 : down * unit + textRoom;
    final picked = _picked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, column) in widget.columns.indexed)
              Expanded(
                child: _ColumnBar(
                  column: column,
                  isPicked: picked == index,
                  isFaded: picked != null && picked != index,
                  above: above,
                  under: under,
                  unit: unit,
                  color: (column.value ?? 0) < 0
                      ? widget.below ?? widget.color
                      : widget.color,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _picked = picked == index ? null : index);
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Text(
            picked == null ? widget.hint : widget.columns[picked].spoken,
            style: TextStyle(
              color: picked == null ? colors.muted : colors.text,
              fontSize: 13,
              fontWeight: picked == null ? FontWeight.w400 : FontWeight.w600,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _ColumnBar extends StatelessWidget {
  const _ColumnBar({
    required this.column,
    required this.isPicked,
    required this.isFaded,
    required this.above,
    required this.under,
    required this.unit,
    required this.color,
    required this.onTap,
  });

  static const _width = 17.0;

  final RecordColumn column;
  final bool isPicked;
  final bool isFaded;
  final double above;
  final double under;
  final double unit;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final value = column.value ?? 0;
    final length = value.abs() * unit;
    final hangs = value < 0;
    const end = Radius.circular(4);
    return Semantics(
      button: true,
      toggled: isPicked,
      enabled: true,
      label: column.spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          children: [
            SizedBox(
              height: above + under,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: above,
                    child: Container(height: 1, color: colors.border),
                  ),
                  if (length > 0)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: hangs ? above + 1 : above - length,
                      child: Center(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 140),
                          opacity: isFaded ? .4 : 1,
                          child: Container(
                            width: _width,
                            height: length,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.vertical(
                                top: hangs ? Radius.zero : end,
                                bottom: hangs ? end : Radius.zero,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (column.text case final text?)
                    Positioned(
                      left: -6,
                      right: -6,
                      top: hangs ? above + length + 3 : null,
                      bottom: hangs ? null : under + length + 2,
                      child: Text(
                        text,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Text(
                column.label,
                maxLines: 1,
                style: TextStyle(
                  color: isPicked ? colors.text : colors.muted,
                  fontSize: 12,
                  fontWeight: isPicked ? FontWeight.w800 : FontWeight.w600,
                  height: 1.35,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
