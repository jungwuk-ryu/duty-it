import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:flutter/material.dart';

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

/// Brings what is chosen into sight as its row opens.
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.maybeOf(
        context,
        axis: Axis.horizontal,
      )?.position.ensureVisible(context.findRenderObject()!, alignment: .5);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
