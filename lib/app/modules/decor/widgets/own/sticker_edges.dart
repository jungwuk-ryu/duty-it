import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/sticker_finish.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';

/// The colours a sticker can have around it, all in one row.
class StickerEdges extends StatelessWidget {
  const StickerEdges({super.key, required this.chosen, required this.onChosen});

  final StickerEdge chosen;
  final ValueChanged<StickerEdge> onChosen;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: '테두리',
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: StickerEdge.values.length * 52),
        child: Row(
          children: [
            for (final edge in StickerEdge.values)
              Expanded(
                child: _Swatch(
                  edge,
                  isChosen: edge == chosen,
                  onTap: () => onChosen(edge),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.edge, {required this.isChosen, required this.onTap});

  final StickerEdge edge;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = edge.color;
    return MergeSemantics(
      child: RadioSemantics(
        isChosen: isChosen,
        child: Semantics(
          label: edge.label,
          child: InkResponse(
            radius: 24,
            onTap: onTap,
            child: SizedBox(
              height: 44,
              child: Center(
                child: LayoutBuilder(
                  builder: (context, constraints) => AnimatedContainer(
                    duration: DuoMotion.durationOf(context),
                    width: math.min(40, constraints.maxWidth),
                    height: math.min(40, constraints.maxWidth),
                    padding: EdgeInsets.all(isChosen ? 5 : 3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isChosen
                            ? colors.text
                            : colors.text.withValues(alpha: 0),
                        width: 2,
                      ),
                    ),
                    child: CustomPaint(
                      painter: _SwatchPainter(
                        color == null ? null : Color(0xFF000000 | color),
                        line: colors.disabled,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.color, {required this.line});

  /// Null for none, which is crossed out.
  final Color? color;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = line;
    if (color case final color?) {
      canvas.drawCircle(center, radius, Paint()..color = color);
      // White on white, and black on black, end somewhere too.
      canvas.drawCircle(center, radius - .5, pen);
      return;
    }
    pen.strokeWidth = 1.6;
    final reach = Offset.fromDirection(-math.pi / 4, radius - .8);
    canvas
      ..drawCircle(center, radius - .8, pen)
      ..drawLine(center - reach, center + reach, pen);
  }

  @override
  bool shouldRepaint(_SwatchPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.line != line;
}
