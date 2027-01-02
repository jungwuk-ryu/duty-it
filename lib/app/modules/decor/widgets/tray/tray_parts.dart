import 'dart:math' as math;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/services/plus/plus_service.dart';
import 'package:duty_it/app/widgets/choice_row.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// Keeps from the sides of the tray. Rows that scroll run on to its edges.
const trayMargin = 12.0;

/// Around a tray that stands beside the calendar, as high as the page: there
/// is room to lay everything out.
class TraySpread extends InheritedWidget {
  const TraySpread({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TraySpread>() != null;

  @override
  bool updateShouldNotify(TraySpread oldWidget) => false;
}

/// What a tool has to offer. Where it is laid out, the [head] stays while the
/// rest scrolls.
class TrayPage extends StatelessWidget {
  const TrayPage({
    super.key,
    this.head,
    this.about,
    this.spacing = 0,
    required this.children,
  });

  final Widget? head;

  /// What of it the [head] shows. Anything else begins at its top.
  final Object? about;
  final double spacing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => TraySpread.of(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?head,
            Expanded(
              child: SingleChildScrollView(
                key: ValueKey(about),
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: spacing,
                  children: children,
                ),
              ),
            ),
          ],
        )
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?head,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: spacing,
              children: children,
            ),
          ],
        );
}

/// Things to choose from: in a row, or all of them where there is room.
class TrayChoices extends StatelessWidget {
  const TrayChoices({
    super.key,
    required this.label,
    this.perRow,
    this.cell,
    this.chosen,
    this.margin = trayMargin,
    required this.children,
  });

  /// What they are, for a screen reader.
  final String label;
  final double margin;

  /// See [ChoiceRow].
  final Size? cell;
  final int? chosen;

  /// How many pictures stand side by side where they are laid out. Words are
  /// as wide as they are.
  final int? perRow;
  final List<Widget> children;

  static const _gap = 7.0;

  @override
  Widget build(BuildContext context) => !TraySpread.of(context)
      ? ChoiceRow(
          margin: margin,
          label: label,
          cell: cell,
          chosen: chosen,
          children: children,
        )
      : Semantics(
          container: true,
          explicitChildNodes: true,
          label: label,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: margin),
            child: LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: _gap,
                // Words have room above and below them to be touched.
                runSpacing: perRow == null ? 0 : _gap,
                children: switch (perRow) {
                  null => [
                    for (final child in children) IntrinsicWidth(child: child),
                  ],
                  final count => [
                    for (final child in children)
                      SizedBox(
                        // A hair less, so that none is sent to the next row
                        // for it.
                        width:
                            (constraints.maxWidth - _gap * (count - 1)) /
                                count -
                            .01,
                        child: child,
                      ),
                  ],
                },
              ),
            ),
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

  static const usual = Size.square(58);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InSight(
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

/// Where another item of one's own may stand.
class FreePlace extends StatelessWidget {
  const FreePlace({super.key});

  /// As many as are in sight at once. Beyond those nobody counts them.
  static const _most = 5;

  /// How many to show beside [items] of them.
  static int countBeside(int items) => switch (PlusService.current?.itemSlots) {
    final slots? => math.max(0, math.min(slots, _most) - items),
    null => 0,
  };

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 58,
    child: CustomPaint(
      painter: DashedOutlinePainter(color: context.colors.border, radius: 18),
    ),
  );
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
  const TrayNote(this.text, {super.key, this.maxLines});

  final String text;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text(
    AppUtils.keepWords(text),
    semanticsLabel: text,
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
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
    this.focusNode,
  });

  final String label;
  final String hint;
  final int maxLength;

  /// What is written there, by this field or by a step back.
  final String text;

  /// Without spaces around it.
  final ValueChanged<String> onChanged;

  final FocusNode? focusNode;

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
    focusNode: widget.focusNode,
    hint: widget.hint,
    maxLength: widget.maxLength,
    onChanged: (text) => widget.onChanged(text.trim()),
  );
}

/// Where a warning stands in the tray.
const trayWarningMargin = EdgeInsets.fromLTRB(trayMargin, 6, trayMargin, 0);
