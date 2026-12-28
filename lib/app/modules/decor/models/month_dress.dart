import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/models/month_decor.dart';
import 'package:duty_it/app/modules/decor/models/paper_look.dart';
import 'package:flutter/foundation.dart';

/// What a month of the calendar wears: the paper it lies on, its title, and
/// what is put on its days.
@immutable
class MonthDress {
  const MonthDress._({
    this.days,
    this.title,
    this.look,
    this.sceneMoves = false,
    this.tool,
  });

  /// Reads [decor] right here, so that whoever builds with it is told once
  /// something changes.
  factory MonthDress.of(
    DecorController decor,
    DateTime month, {
    required bool isDark,
  }) {
    if (!decor.isShown) return const MonthDress._();
    final worn = decor.decor;
    return MonthDress._(
      days: MonthDecor(worn, month),
      title: worn.titleOf(month),
      look: PaperLook.of(worn, month: month, isDark: isDark),
      sceneMoves: decor.book.scenesMove.value,
      tool: decor.isOn.value ? decor.tool.value : null,
    );
  }

  /// A month as it comes.
  static const plain = MonthDress._();

  /// Null for one that has nothing on it.
  final MonthDecor? days;
  final MonthTitle? title;
  final PaperLook? look;
  final bool sceneMoves;

  /// What it is being decorated with. Null while it is not.
  final DecorTool? tool;

  bool get isWorkedOn => tool != null;

  PixelScene? get scene => look?.scene;
}
