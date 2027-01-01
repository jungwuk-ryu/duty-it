import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// What the bar on top has to tell between its name and its buttons, in the
/// room they leave.
class BarPill extends StatelessWidget {
  const BarPill({
    super.key,
    required this.label,
    required this.text,
    this.shorter,
    required this.onTap,
    this.leading,
    this.leadingInset = 5,
    this.trailing,
    this.height = 34,
  });

  /// What a screen reader says for all of it.
  final String label;
  final InlineSpan text;

  /// Stands in for [text] where that would come out too small to read.
  final InlineSpan? shorter;
  final VoidCallback onTap;
  final Widget? leading;

  /// How far [leading] is from the edge.
  final double leadingInset;

  /// After [text], such as a sign that there is a choice.
  final Widget? trailing;
  final double height;

  /// Narrower than this there would be nothing to read on it.
  static const _leastWidth = 84.0;

  /// How much smaller than it should be [text] may come out.
  static const _leastScale = .85;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _leastWidth
        ? const SizedBox.shrink()
        : _pill(context),
  );

  Widget _pill(BuildContext context) {
    final colors = context.colors;
    final style = TextStyle(
      color: colors.text,
      fontFamily: FontFamily.pretendard,
      fontSize: 13,
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
      height: 1.3,
    );
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: height,
          padding: EdgeInsets.fromLTRB(
            leading == null ? 12 : leadingInset,
            0,
            11,
            0,
          ),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(height / 2),
            border: Border.all(color: colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              ?leading,
              Flexible(
                child: LayoutBuilder(
                  builder: (context, room) => FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      shorter != null &&
                              _widthOf(context, style) * _leastScale >
                                  room.maxWidth
                          ? shorter!
                          : text,
                      maxLines: 1,
                      style: style,
                    ),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }

  double _widthOf(BuildContext context, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(style: style, children: [text]),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
