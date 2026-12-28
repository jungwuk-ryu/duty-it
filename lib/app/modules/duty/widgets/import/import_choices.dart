import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_brushes.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_type_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// What a sign or a day may stand for: the likely duties first, and the others
/// once somebody asks for them.
class ImportChoices extends StatefulWidget {
  const ImportChoices({
    super.key,
    required this.types,
    required this.used,
    required this.selected,
    required this.onSelected,
    required this.noneLabel,
    required this.isNone,
    this.hint,
    this.word,
    this.isNamed = false,
  });

  /// All there are to choose from.
  final List<DutyType> types;

  /// The ids of those that are in what is brought in, or in every roster.
  final Set<String> used;

  /// The duty it is now, by its id.
  final String? selected;

  /// Null for none of them.
  final ValueChanged<String?> onSelected;

  /// How to say that it is none of them, and whether that was said.
  final String noneLabel;
  final bool isNone;

  /// What it looks like, to offer first.
  final String? hint;

  /// How it is written in the other calendar, for making a duty of it.
  final String? word;

  /// With the names of the duties beside their letters.
  final bool isNamed;

  @override
  State<ImportChoices> createState() => _ImportChoicesState();
}

class _ImportChoicesState extends State<ImportChoices> {
  bool _showsAll = false;

  void _choose(String? typeId) {
    HapticFeedback.selectionClick();
    widget.onSelected(typeId);
  }

  Future<void> _create() async {
    final id = await DutyTypeSheet.create(context, word: widget.word ?? '');
    if (id != null && mounted) widget.onSelected(id);
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.types;
    final likely = {
      ?widget.hint,
      ?widget.selected,
      ...widget.used,
      // What somebody made for their own ward is there to be used.
      if (widget.isNamed)
        for (final type in all)
          if (!type.isBuiltIn) type.id,
    };
    final shown = [
      for (final type in all)
        if (type.id == widget.hint) type,
      for (final type in all)
        if (type.id != widget.hint && (_showsAll || likely.contains(type.id)))
          type,
    ];
    return DutyBrushWrap(
      types: shown,
      selected: widget.selected,
      canErase: false,
      onSelected: _choose,
      isNamed: widget.isNamed,
      others: [
        if (shown.length < all.length)
          DutyChoice(
            label: '다른 근무',
            onTap: () => setState(() => _showsAll = true),
          )
        else
          DutyChoice(label: '새 근무', onTap: _create),
        DutyChoice(
          label: widget.noneLabel,
          isSelected: widget.isNone,
          onTap: () => _choose(null),
        ),
      ],
    );
  }
}
