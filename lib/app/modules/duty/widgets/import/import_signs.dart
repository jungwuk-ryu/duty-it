import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_choices.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';

/// What each sign was read as. A wrong one is put right once, for all the
/// days that have it.
class ImportSigns<T extends SeenSign> extends StatefulWidget {
  const ImportSigns({
    super.key,
    required this.signs,
    required this.title,
    required this.pieceOf,
    required this.types,
    required this.used,
    required this.onAnswer,
  });

  /// Those nobody knows are left out.
  final List<T> signs;

  /// Before how many there are.
  final String title;

  /// What a sign looks like, in the size it is given.
  final Widget Function(T sign, Size size) pieceOf;
  final List<DutyType> types;
  final Set<String> used;
  final void Function(T sign, SignAnswer answer) onAnswer;

  @override
  State<ImportSigns<T>> createState() => _ImportSignsState<T>();
}

class _ImportSignsState<T extends SeenSign> extends State<ImportSigns<T>> {
  T? _open;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final signs = [
      for (final sign in widget.signs)
        if (sign.answer != null) sign,
    ];
    if (signs.isEmpty) return const SizedBox(width: double.infinity);
    return DutyCardFrame(
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              '${widget.title} ${signs.length}가지',
              style: TextStyle(
                color: colors.text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.4,
              ),
            ),
          ),
          Text(
            '다르면 눌러서 바꿔요',
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 4),
          for (final sign in signs) _row(sign),
        ],
      ),
    );
  }

  Widget _row(T sign) {
    final colors = context.colors;
    final isOpen = sign == _open;
    final type = widget.types
        .where((type) => type.id == sign.typeId)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Semantics(
            button: true,
            expanded: isOpen,
            child: InkWell(
              onTap: () => setState(() => _open = isOpen ? null : sign),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  spacing: 10,
                  children: [
                    widget.pieceOf(sign, const Size(66, 38)),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: colors.muted,
                    ),
                    if (type != null) DutyTile(type, size: 34),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            type?.name ?? '근무 아님',
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.2,
                              height: 1.4,
                            ),
                          ),
                          Text(
                            [
                              '${sign.count}칸',
                              if (sign.isRemembered) '기억하고 있었어요',
                            ].join(' · '),
                            style: TextStyle(
                              color: colors.secondaryText,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isOpen
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: colors.muted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        AppAnimatedSize(
          child: !isOpen
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(0, 4, 0, 12),
                  child: ImportChoices(
                    types: widget.types,
                    used: widget.used,
                    selected: sign.typeId,
                    onSelected: (typeId) =>
                        widget.onAnswer(sign, SignAnswer.of(typeId)),
                    noneLabel: '근무가 아니에요',
                    isNone: sign.answer == const SignAnswer.none(),
                    word: sign.word,
                    isNamed: true,
                  ),
                ),
        ),
      ],
    );
  }
}
