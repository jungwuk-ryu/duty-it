import 'dart:async';
import 'dart:convert';

import 'package:duty_it/app/core/duty/duty_export.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/share/share_year_sheet.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/shared_file.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The way to the roster as a file, at the end of a month's or a year's
/// records.
class ExportCard extends StatelessWidget {
  const ExportCard({super.key, required this.from, required this.to});

  final DateTime from;
  final DateTime to;

  @override
  Widget build(BuildContext context) => DutyCardFrame(
    margin: const EdgeInsets.fromLTRB(16, 26, 16, 0),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    child: Column(
      children: [
        if (from.month != to.month)
          RecordLink(
            icon: Icons.ios_share_rounded,
            title: '한 장으로 보내기',
            note: '한 해를 담은 이미지나 PDF',
            onTap: () =>
                unawaited(ShareYearSheet.show(context, year: from.year)),
          ),
        RecordLink(
          icon: Icons.table_chart_outlined,
          title: '기록 저장하기',
          note: '날짜마다 한 줄인 표 파일',
          onTap: () => unawaited(ExportSheet.show(context, from: from, to: to)),
        ),
      ],
    ),
  );
}

/// Asks what goes into the file, then hands it to the system's share sheet.
class ExportSheet extends StatelessWidget {
  const ExportSheet({super.key, required this.from, required this.to});

  final DateTime from;
  final DateTime to;

  static Future<void> show(
    BuildContext context, {
    required DateTime from,
    required DateTime to,
  }) => ConditionSheet.show(context, (_) => ExportSheet(from: from, to: to));

  String get _period =>
      from.month == to.month ? '${from.year}년 ${from.month}월' : '${from.year}년';

  Future<void> _share(BuildContext context, {required bool withRecords}) async {
    final table = DutyExport.table(
      Get.find<DutyStore>().roster.value,
      from: from,
      to: to,
      withRecords: withRecords,
    );
    // A tablet points at what was tapped.
    final box = context.findRenderObject() as RenderBox?;
    final origin = box == null
        ? null
        : box.localToGlobal(Offset.zero) & box.size;
    Navigator.of(context).pop();
    if (table == null) return;
    try {
      await SharedFile.send(
        // Without the mark, spreadsheets take Korean for another encoding.
        utf8.encode('\uFEFF$table'),
        name: '듀잇 근무표 $_period.csv',
        type: 'text/csv',
        origin: origin,
      );
    } catch (_) {
      AppUtils.showSnackBar('파일을 만들지 못했어요. 다시 시도해 주세요');
    }
  }

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '$_period 기록 저장하기',
    note: '엑셀용 표. 이름 · 병원 · 금액 제외',
    children: [
      SettingsCard(
        child: Column(
          children: [
            SettingsTile(
              icon: Icons.calendar_month_outlined,
              title: '근무만',
              subtitle: '날짜와 근무, 시작과 끝 시각',
              onTap: () => unawaited(_share(context, withRecords: false)),
            ),
            SettingsTile(
              icon: Icons.edit_note_rounded,
              title: '초과 근무와 식사 기록까지',
              subtitle: '적어 둔 것만',
              onTap: () => unawaited(_share(context, withRecords: true)),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
    ],
  );
}
