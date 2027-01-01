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
    this.cell,
    this.chosen,
    required this.children,
  });

  /// What they are, for a screen reader.
  final String label;
  final double spacing;

  /// From the sides, until it is scrolled.
  final double margin;

  /// How large each of them is, where there may be a great many: then only
  /// those in sight are built.
  final Size? cell;

  /// Which one is chosen, for a row that is not built as a whole.
  final int? chosen;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    label: label,
    child: switch (cell) {
      null => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: margin),
        child: Row(spacing: spacing, children: children),
      ),
      final cell => _LongRow(
        cell: cell,
        spacing: spacing,
        margin: margin,
        chosen: chosen,
        children: children,
      ),
    },
  );
}

class _LongRow extends StatefulWidget {
  const _LongRow({
    required this.cell,
    required this.spacing,
    required this.margin,
    required this.chosen,
    required this.children,
  });

  final Size cell;
  final double spacing;
  final double margin;
  final int? chosen;
  final List<Widget> children;

  @override
  State<_LongRow> createState() => _LongRowState();
}

class _LongRowState extends State<_LongRow> {
  final _scroller = ScrollController();

  double get _step => widget.cell.width + widget.spacing;

  @override
  void initState() {
    super.initState();
    _show(atOnce: true);
  }

  @override
  void didUpdateWidget(_LongRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.chosen != oldWidget.chosen) _show();
  }

  @override
  void dispose() {
    _scroller.dispose();
    super.dispose();
  }

  /// Brings the chosen one near enough to be built. It sees to the rest by
  /// itself: see [InSight].
  void _show({bool atOnce = false}) {
    if (widget.chosen == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chosen = widget.chosen;
      if (!mounted || chosen == null || !_scroller.hasClients) return;
      final row = _scroller.position;
      final start = widget.margin + chosen * _step;
      final isInSight =
          start >= row.pixels &&
          start + widget.cell.width <= row.pixels + row.viewportDimension;
      if (isInSight) return;
      final middle = start - (row.viewportDimension - widget.cell.width) / 2;
      final to = middle.clamp(row.minScrollExtent, row.maxScrollExtent);
      if (atOnce || MediaQuery.disableAnimationsOf(context)) {
        row.jumpTo(to);
      } else {
        row.animateTo(
          to,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.cell.height,
    child: ListView.builder(
      controller: _scroller,
      scrollDirection: Axis.horizontal,
      // After the last one there is no gap.
      padding: EdgeInsets.only(
        left: widget.margin,
        right: widget.margin - widget.spacing,
      ),
      itemExtent: _step,
      itemCount: widget.children.length,
      findChildIndexCallback: (key) {
        final index = widget.children.indexWhere((child) => child.key == key);
        return index < 0 ? null : index;
      },
      itemBuilder: (_, index) => Padding(
        key: widget.children[index].key,
        padding: EdgeInsets.only(right: widget.spacing),
        child: widget.children[index],
      ),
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
