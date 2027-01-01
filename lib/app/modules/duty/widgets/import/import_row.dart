import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/capture/capture_image.dart';
import 'package:duty_it/app/core/duty/capture/ward_table.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/import/capture_piece.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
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
          daysOf: (row) => _daysOf(table, row).toList(),
          nameOf: (row) => _nameOf(table, row),
          onChosen: (row) {
            HapticFeedback.selectionClick();
            controller.row.value = row;
          },
        ),
      ],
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
    ...[
      for (final (index, type) in _daysOf(table, row).indexed)
        if (table.firstDay + index case final day
            when table.shows(table.rows[row], day))
          '$day일 ${type?.name ?? '빈칸'}',
    ].take(5),
  ].join(', ');
}

class _Table extends StatelessWidget {
  const _Table({
    required this.table,
    required this.image,
    required this.chosen,
    required this.daysOf,
    required this.nameOf,
    required this.onChosen,
  });

  final WardTable table;
  final ui.Image image;
  final int? chosen;
  final List<DutyType?> Function(int row) daysOf;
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
      final width = table.picture.width * scale;
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            _Dates(
              days: table.days,
              start: table.namesWidth * scale,
              width: table.dayWidth * scale,
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: HeldImage(
                image: image,
                builder: (context, image) => SizedBox(
                  width: width,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var row = 0; row < table.rows.length; row++)
                        _Row(
                          part: _partOf(row),
                          scale: scale,
                          image: image,
                          name: nameOf(row),
                          isChosen: row == chosen,
                          isBehind: chosen != null && row != chosen,
                          onTap: () => onChosen(row),
                          read: row != chosen
                              ? null
                              : _Read(
                                  days: [
                                    for (final (index, type) in daysOf(
                                      row,
                                    ).indexed)
                                      (
                                        day: table.days[index],
                                        type: type,
                                        isShown: table.shows(
                                          table.rows[row],
                                          table.days[index],
                                        ),
                                      ),
                                  ],
                                  start: table.namesWidth * scale,
                                  width: table.dayWidth * scale,
                                ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  /// The part of the picture that is [row], down to the next one.
  Rect _partOf(int row) {
    final rows = table.rows;
    final CaptureImage(:width, :height) = table.picture;
    return Rect.fromLTRB(
      0,
      row == 0 ? 0 : rows[row].box.top.toDouble(),
      width.toDouble(),
      (row + 1 < rows.length ? rows[row + 1].box.top : height).toDouble(),
    );
  }
}

/// Somebody's row as it is on the photo. The chosen one opens, with what was
/// read right under it, and the others step back.
class _Row extends StatelessWidget {
  const _Row({
    required this.part,
    required this.scale,
    required this.image,
    required this.name,
    required this.isChosen,
    required this.isBehind,
    required this.onTap,
    required this.read,
  });

  /// Where it is on [image].
  final Rect part;
  final double scale;
  final ui.Image image;
  final String name;
  final bool isChosen;
  final bool isBehind;
  final VoidCallback onTap;

  /// What was read from it. Null for one that is closed.
  final Widget? read;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: BoxDecoration(
      border: isChosen
          ? Border.all(color: context.colors.accent, width: 2.5)
          : null,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: part.height * scale,
          child: RadioSemantics(
            isChosen: isChosen,
            child: Semantics(
              button: true,
              label: name,
              child: CustomPaint(
                painter: _PartPainter(image, part),
                child: AnimatedContainer(
                  duration: DuoMotion.durationOf(context),
                  color: context.colors.canvas.withValues(
                    alpha: isBehind ? .6 : 0,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(onTap: onTap),
                  ),
                ),
              ),
            ),
          ),
        ),
        AppAnimatedSize(
          onEnd: isChosen ? () => _bringUp(context) : null,
          child: read ?? const SizedBox(width: double.infinity),
        ),
      ],
    ),
  );

  /// The last rows open beyond the edge of the page. Only the page moves, not
  /// the days, which stay where they were scrolled to.
  static void _bringUp(BuildContext context) {
    if (!context.mounted) return;
    final row = context.findRenderObject();
    final table = Scrollable.maybeOf(context)?.context.findRenderObject();
    if (row is! RenderBox || table is! RenderBox) return;
    final place = row.localToGlobal(Offset.zero, ancestor: table);
    table.showOnScreen(
      rect: Rect.fromLTWH(0, place.dy, table.size.width, row.size.height),
      duration: DuoMotion.durationOf(context),
      curve: Curves.easeOutCubic,
    );
  }
}

/// A day of a row, and what was read there if the photo shows it.
typedef _ReadDay = ({int day, DutyType? type, bool isShown});

/// What was read on each day of a row, under the day it was read from.
class _Read extends StatelessWidget {
  const _Read({required this.days, required this.start, required this.width});

  final List<_ReadDay> days;
  final double start;
  final double width;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: context.colors.secondaryText,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.4,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return ExcludeSemantics(
      child: ColoredBox(
        color: context.colors.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 0, 9),
          child: Row(
            children: [
              SizedBox(
                width: start,
                // Names beyond the edge of the photo leave no room for it.
                child: start < 40
                    ? null
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '읽은 결과',
                          textAlign: TextAlign.end,
                          maxLines: 1,
                          textScaler: TextScaler.noScaling,
                          style: style,
                        ),
                      ),
              ),
              for (final (:day, :type, :isShown) in days)
                SizedBox(
                  width: width,
                  child: Column(
                    spacing: 3,
                    children: [
                      Text(
                        '$day',
                        textScaler: TextScaler.noScaling,
                        style: style,
                      ),
                      if (isShown)
                        DutyTile(type, size: math.min(36, width - 5)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws a part of a picture over all the room there is.
class _PartPainter extends CustomPainter {
  const _PartPainter(this.image, this.part);

  final ui.Image image;
  final Rect part;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    part,
    Offset.zero & size,
    Paint()..filterQuality = FilterQuality.medium,
  );

  @override
  bool shouldRepaint(_PartPainter oldDelegate) =>
      image != oldDelegate.image || part != oldDelegate.part;
}

/// The days over their columns.
class _Dates extends StatelessWidget {
  const _Dates({required this.days, required this.start, required this.width});

  final List<int> days;
  final double start;
  final double width;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: EdgeInsets.only(left: start),
      child: Row(
        children: [
          for (final day in days)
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
