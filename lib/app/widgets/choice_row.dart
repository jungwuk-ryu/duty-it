import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Things to choose from side by side. More of them come in from the side.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.label,
    this.spacing = 6,
    required this.margin,
    required this.children,
  });

  /// What they are, for a screen reader.
  final String label;
  final double spacing;

  /// From the sides, until it is scrolled.
  final double margin;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: Row(spacing: spacing, children: children),
    ),
  );
}

/// A word to choose in a [ChoiceRow], as the chips above the lists.
class ChoiceTag extends StatelessWidget {
  const ChoiceTag({
    super.key,
    required this.label,
    required this.isOn,
    required this.onTap,
    this.leading,
  });

  final String label;
  final bool isOn;
  final VoidCallback onTap;

  /// In front of the word, such as the color it stands for.
  final Widget? leading;

  @override
  Widget build(BuildContext context) => InSight(
    isWanted: isOn,
    child: CategoryTag(
      compact: true,
      name: label,
      leading: leading,
      isSelected: isOn,
      onTap: onTap,
    ),
  );
}

/// Brings what is chosen into sight, as its row opens and when something else
/// than a tap on it chose it.
class InSight extends StatefulWidget {
  const InSight({super.key, required this.isWanted, required this.child});

  final bool isWanted;
  final Widget child;

  @override
  State<InSight> createState() => _InSightState();
}

class _InSightState extends State<InSight> {
  @override
  void initState() {
    super.initState();
    if (!widget.isWanted) return;
    _afterLayout((position, box) => position.ensureVisible(box, alignment: .5));
  }

  @override
  void didUpdateWidget(InSight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isWanted || oldWidget.isWanted) return;
    _afterLayout((position, box) {
      final viewport = RenderAbstractViewport.of(box);
      // Where a finger is, nothing should move that need not.
      if (position.pixels <= viewport.getOffsetToReveal(box, 0).offset &&
          position.pixels >= viewport.getOffsetToReveal(box, 1).offset) {
        return;
      }
      position.ensureVisible(
        box,
        alignment: .5,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _afterLayout(void Function(ScrollPosition position, RenderBox box) act) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final row = Scrollable.maybeOf(context, axis: Axis.horizontal);
      if (row == null) return;
      act(row.position, context.findRenderObject()! as RenderBox);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
