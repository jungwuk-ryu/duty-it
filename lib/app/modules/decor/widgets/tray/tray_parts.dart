import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Keeps from the sides of the tray. Rows that scroll run on to its edges.
const trayMargin = 12.0;

/// Things to choose from side by side. More of them come in from the side.
class TrayRow extends StatelessWidget {
  const TrayRow({
    super.key,
    required this.label,
    this.spacing = 6,
    this.margin = trayMargin,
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

/// A word to choose, as the chips above the lists.
class TrayChip extends StatelessWidget {
  const TrayChip({
    super.key,
    required this.label,
    required this.isOn,
    required this.onTap,
  });

  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _InSight(
    isWanted: isOn,
    child: CategoryTag(
      compact: true,
      name: label,
      isSelected: isOn,
      onTap: onTap,
    ),
  );
}

/// A picture to choose, with a rim around the one that is on.
class TrayCell extends StatelessWidget {
  const TrayCell({
    super.key,
    required this.label,
    required this.isOn,
    required this.onTap,
    this.width = 58,
    this.height = 58,
    required this.child,
  });

  final String label;
  final bool isOn;
  final VoidCallback onTap;
  final double width;
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _InSight(
      isWanted: isOn,
      child: Semantics(
        button: true,
        selected: isOn,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: isOn ? colors.surface : colors.mutedSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: isOn
                ? BorderSide(color: colors.text, width: 2.5)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(width: width, height: height, child: child),
          ),
        ),
      ),
    );
  }
}

/// Brings what is chosen into sight as its row opens.
class _InSight extends StatefulWidget {
  const _InSight({required this.isWanted, required this.child});

  final bool isWanted;
  final Widget child;

  @override
  State<_InSight> createState() => _InSightState();
}

class _InSightState extends State<_InSight> {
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

/// A line under the things to choose from: what about them, and what can be
/// done.
class TrayLine extends StatelessWidget {
  const TrayLine({super.key, this.margin = trayMargin, required this.children});

  final double margin;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(horizontal: margin),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(spacing: 6, children: children),
    ),
  );
}

class TrayNote extends StatelessWidget {
  const TrayNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    style: TextStyle(
      color: context.colors.secondaryText,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      height: 1.4,
    ),
  );
}

/// Something small to do with what is chosen.
class TrayAction extends StatelessWidget {
  const TrayAction({
    super.key,
    required this.label,
    required this.onTap,
    this.spoken,
  });

  final String label;

  /// Said in place of the [label], where that leaves open what it is about.
  final String? spoken;

  /// Null while it cannot be done.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      backgroundColor: context.colors.mutedSurface,
      foregroundColor: context.colors.text,
      disabledBackgroundColor: context.colors.mutedSurface,
      disabledForegroundColor: context.colors.secondaryText,
      minimumSize: const Size(48, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 13,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
    ),
    child: Text(label, semanticsLabel: spoken),
  );
}

/// A line to write on something. Give it a key of what is written on: another
/// has a text of its own.
class TrayField extends StatefulWidget {
  const TrayField({
    super.key,
    required this.label,
    required this.hint,
    required this.maxLength,
    required this.text,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final int maxLength;

  /// What is written there, by this field or by a step back.
  final String text;

  /// Without spaces around it.
  final ValueChanged<String> onChanged;

  @override
  State<TrayField> createState() => _TrayFieldState();
}

class _TrayFieldState extends State<TrayField> {
  late final _controller = TextEditingController(text: widget.text);

  @override
  void didUpdateWidget(TrayField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A space at the end is still being typed.
    if (widget.text != _controller.text.trim()) {
      _controller.value = TextEditingValue(
        text: widget.text,
        selection: TextSelection.collapsed(offset: widget.text.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DutyTextField(
    label: widget.label,
    controller: _controller,
    hint: widget.hint,
    maxLength: widget.maxLength,
    onChanged: (text) => widget.onChanged(text.trim()),
  );
}

/// Where a warning stands in the tray.
const trayWarningMargin = EdgeInsets.fromLTRB(trayMargin, 6, trayMargin, 0);
