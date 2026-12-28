import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/modules/duty/widgets/import/import_parts.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The ward's roster laid flat, for somebody to point out their own row.
class ImportRow extends StatelessWidget {
  const ImportRow({super.key, required this.controller});

  final DutyImportController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final table = controller.table.value;
    final image = controller.tableImage;
    // On its way out there may be nothing left to choose from.
    if (table == null || image == null) return const SizedBox.expand();
    final chosen = controller.row.value;
    return QuestionPage(
      title: '내 줄 고르기',
      question: '내 줄을 눌러주세요',
      note: '이름은 읽지 않아요. 고른 줄만 옮겨요',
      sectionGap: 16,
      sections: [
        _Table(
          table: table,
          image: image,
          chosen: chosen,
          nameOf: (row) => _nameOf(table, row),
          onChosen: (row) {
            HapticFeedback.selectionClick();
            controller.row.value = row;
          },
        ),
      ],
      outcome: _FirstWeek(
        days: chosen == null ? null : _daysOf(table, chosen).take(7).toList(),
      ),
      button: AppNormalButton(
        text: chosen == null ? '내 줄을 눌러주세요' : '이 줄로 계속하기',
        enabled: chosen != null,
        onTap: controller.takeRow,
      ),
      onBack: controller.back,
    );
  });

  /// What was read on each day of [row]. A letter nobody knows yet is asked
  /// for later.
  Iterable<DutyType?> _daysOf(WardTable table, int row) sync* {
    final types = controller.roster.types;
    for (final (:isWritten, :meaning) in table.previewOf(table.rows[row])) {
      yield isWritten ? types[meaning?.typeId] ?? _unknown : null;
    }
  }

  static const _unknown = DutyType(
    id: '',
    letter: '?',
    name: '모르는 글자',
    kind: DutyKind.unknown,
  );

  /// Names are not read, so a row is told by its place and its first days.
  String _nameOf(WardTable table, int row) => [
    '${row + 1}번째 줄',
    for (final (index, type) in _daysOf(table, row).take(5).indexed)
      '${index + 1}일 ${type?.name ?? '빈칸'}',
  ].join(', ');
}

/// The first days of the chosen row as they were read.
class _FirstWeek extends StatelessWidget {
  const _FirstWeek({required this.days});

  /// Null as long as there is no such row.
  final List<DutyType?>? days;

  @override
  Widget build(BuildContext context) {
    final days = this.days;
    return ExcludeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            days == null ? '누른 줄의 첫 주가 여기 보여요' : '첫 주는 이렇게 읽었어요',
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 14,
              height: 1.45,
            ),
          ),
          ImportDays([
            for (var day = 1; day <= 7; day++)
              ('$day일', days?.elementAtOrNull(day - 1)),
          ]),
        ],
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({
    required this.table,
    required this.image,
    required this.chosen,
    required this.nameOf,
    required this.onChosen,
  });

  final WardTable table;
  final ui.Image image;
  final int? chosen;
  final String Function(int row) nameOf;
  final ValueChanged<int> onChosen;

  /// How high a row should be for a finger, and has to be at least.
  static const _reach = 44.0;
  static const _least = 32.0;

  double _scaleFor(BuildContext context, double width) {
    final heights = [for (final row in table.rows) row.box.height]..sort();
    final usual = heights[heights.length ~/ 2];
    final reach = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.5)
        .scale(_reach);
    // Long names must leave some room for the days beside them.
    final beside = width * .6 / table.namesWidth;
    return math.max(
      width / table.picture.width,
      math.min(reach / usual, math.max(beside, _least / usual)),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = _scaleFor(context, constraints.maxWidth);
      final size = Size(
        table.picture.width * scale,
        table.picture.height * scale,
      );
      Rect placeOf(int row) {
        final box = table.rows[row].box;
        return Rect.fromLTRB(
          0,
          box.top * scale,
          size.width,
          box.bottom * scale,
        );
      }

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            _Dates(
              count: table.shown,
              start: table.namesWidth * scale,
              width: table.dayWidth * scale,
            ),
            SizedBox.fromSize(
              size: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: HeldImage(
                        image: image,
                        builder: (context, image) => RawImage(
                          image: image,
                          fit: BoxFit.fill,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
                  ),
                  for (var row = 0; row < table.rows.length; row++)
                    Positioned.fromRect(
                      rect: placeOf(row),
                      child: RadioSemantics(
                        isChosen: row == chosen,
                        child: Semantics(
                          button: true,
                          label: nameOf(row),
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(onTap: () => onChosen(row)),
                          ),
                        ),
                      ),
                    ),
                  if (chosen case final chosen?)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: TweenAnimationBuilder(
                          tween: RectTween(end: placeOf(chosen)),
                          duration: DuoMotion.durationOf(context),
                          curve: Curves.easeOutCubic,
                          builder: (context, place, _) => CustomPaint(
                            painter: _ChosenPainter(
                              place!,
                              veil: context.colors.canvas.withValues(alpha: .6),
                              outline: context.colors.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// The days over their columns.
class _Dates extends StatelessWidget {
  const _Dates({required this.count, required this.start, required this.width});

  final int count;
  final double start;
  final double width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: EdgeInsets.only(left: start),
      child: Row(
        children: [
          for (var day = 1; day <= count; day++)
            SizedBox(
              width: width,
              child: Text(
                '$day',
                textAlign: TextAlign.center,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: context.colors.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Steps the other rows back behind the chosen one.
class _ChosenPainter extends CustomPainter {
  const _ChosenPainter(this.place, {required this.veil, required this.outline});

  final Rect place;
  final Color veil;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    final row = RRect.fromRectAndRadius(
      place.inflate(2),
      const Radius.circular(8),
    );
    canvas
      ..drawPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect((Offset.zero & size).inflate(1)),
          Path()..addRRect(row),
        ),
        Paint()..color = veil,
      )
      ..drawRRect(
        row,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = outline,
      );
  }

  @override
  bool shouldRepaint(_ChosenPainter oldDelegate) =>
      place != oldDelegate.place ||
      veil != oldDelegate.veil ||
      outline != oldDelegate.outline;
}
