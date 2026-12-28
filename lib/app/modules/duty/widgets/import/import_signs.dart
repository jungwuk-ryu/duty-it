import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_choices.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_sign_piece.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';

/// What each sign was read as. A wrong one is put right once, for all the
/// days that have it.
class ImportSigns extends StatefulWidget {
  const ImportSigns({
    super.key,
    required this.controller,
    required this.import,
  });

  final DutyImportController controller;
  final DutyImport import;

  @override
  State<ImportSigns> createState() => _ImportSignsState();
}

class _ImportSignsState extends State<ImportSigns> {
  ImportSign? _open;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final signs = [
      for (final sign in widget.import.signs)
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
              widget.import.source == ImportSource.phone
                  ? '찾은 제목 ${signs.length}가지'
                  : '알아본 표시 ${signs.length}가지',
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

  Widget _row(ImportSign sign) {
    final colors = context.colors;
    final isOpen = sign == _open;
    final type = widget.controller.roster.types[sign.typeId];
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
                    ImportSignPiece(
                      controller: widget.controller,
                      sign: sign,
                      size: const Size(66, 38),
                    ),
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
                    controller: widget.controller,
                    selected: sign.typeId,
                    onSelected: (typeId) => widget.controller.answer(
                      sign,
                      typeId == null
                          ? const SignAnswer.none()
                          : SignAnswer.duty(typeId),
                    ),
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
