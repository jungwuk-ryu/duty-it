import 'package:flutter/material.dart';

/// Reflows the existing filter controls when text scaling or a fold narrows them.
class AdaptiveFilterRow extends StatelessWidget {
  const AdaptiveFilterRow({super.key, required this.children});
  final List<Widget> children;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) => OverflowBar(
    alignment: MainAxisAlignment.spaceBetween,
    overflowAlignment: OverflowBarAlignment.start,
    overflowSpacing: _gap,
    children: [
      // The filters wrap among themselves too.
      Wrap(
        spacing: _gap,
        runSpacing: _gap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Each keeps the width of its content, as it had in a row.
          for (final child in children.sublist(0, children.length - 1))
            IntrinsicWidth(child: child),
        ],
      ),
      IntrinsicWidth(child: children.last),
    ],
  );
}
