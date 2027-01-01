import 'package:duty_it/app/core/duty/capture/capture_marks.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_signs.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:flutter/material.dart';

/// A sign as it is in the other calendar.
class ImportSignPiece extends StatelessWidget {
  const ImportSignPiece({
    super.key,
    required this.controller,
    required this.sign,
    this.size = const Size(80, 46),
  });

  final DutyImportController controller;
  final ImportSign sign;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final month = sign.month;
    final MarkLook look;
    switch (sign.sign) {
      case WrittenSign(:final title):
        return NotePiece(title, size: size);
      case DrawnSign(look: final drawn):
        look = drawn;
    }
    // Where the whole cell is filled, its colour is the sign, and what is
    // written in it lies on that.
    final cell = look.kind == MarkKind.tint ? look : null;
    final isBare = cell != null && cell.shape == null;
    return SizedBox.fromSize(
      size: size,
      child: CapturePiece(
        image: isBare ? null : controller.imageOf(month),
        box: sign.box!,
        ground: cell?.color ?? month.reading!.ground,
        margin: 6,
        radius: 12,
      ),
    );
  }
}
