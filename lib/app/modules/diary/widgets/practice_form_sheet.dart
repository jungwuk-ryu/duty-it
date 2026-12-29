import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/practice_form.dart';
import 'package:duty_it/app/core/documents/form_file.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/report_error.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/diary/widgets/locked_pages.dart';
import 'package:duty_it/app/modules/diary/widgets/practice_paper.dart';
import 'package:duty_it/app/modules/diary/widgets/while_in_sight.dart';
import 'package:duty_it/app/modules/duty/widgets/check_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_lock.dart';
import 'package:duty_it/app/services/shared_file.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Hands in what a student wrote the way a school wants it: only the words, in
/// a table whose cells are called what the school calls them.
class PracticeFormSheet extends StatefulWidget {
  const PracticeFormSheet({super.key, required this.day});

  final DateTime day;

  static Future<void> show(BuildContext context, DateTime day) =>
      ConditionSheet.show<void>(context, (_) => PracticeFormSheet(day: day));

  @override
  State<PracticeFormSheet> createState() => _PracticeFormSheetState();
}

class _PracticeFormSheetState extends State<PracticeFormSheet> {
  final DiaryBook _book = Get.find();
  final DiaryLock? _lock = DiaryLock.current;

  static const _title = '학교 양식으로 내보내기';

  FormReach _reach = FormReach.page;
  bool _isCovered = true;
  bool _isBusy = false;

  Future<void> _send(FormFile file, List<DiaryPage> pages) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isBusy = true);
    final form = _book.form.value;
    try {
      final content = await file.write(
        form.filledWith(pages, isCovered: _isCovered),
      );
      if (!mounted) return;
      // A tablet points at what was tapped.
      final box = context.findRenderObject() as RenderBox?;
      await SharedFile.send(
        content,
        name: '${form.fileNameFor(pages)}.${file.extension}',
        type: file.type,
        origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      );
    } catch (error, stack) {
      // What the student wrote is not to be reported along with it.
      unawaited(reportError('Form not sent (${error.runtimeType})', stack));
      AppUtils.showSnackBar('파일을 만들지 못했어요. 다시 시도해 주세요');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    if (_lock case final lock? when lock.isLocked) {
      return LockedSheet(lock, title: _title);
    }
    final form = _book.form.value;
    final at = (role: DiaryRole.student, day: widget.day);
    final reaches = PracticeForm.reachesFrom(
      _book.find(at) ?? DiaryPage.blank(at.role, at.day),
      _book.pagesOf(DiaryRole.student),
    );
    final reach = reaches.containsKey(_reach) ? _reach : FormReach.page;
    final pages = reaches[reach]!;
    final patients = PracticeForm.patientsIn(pages);
    return ConditionSheet(
      title: _title,
      note: '꾸민 건 빼고 글만 칸에 맞춰요',
      footer: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TwoButtons(
          quiet: '한글 파일',
          onQuiet: _isBusy
              ? null
              : () => unawaited(_send(FormFile.hangul, pages)),
          main: 'PDF로 내보내기',
          onMain: _isBusy ? null : () => unawaited(_send(FormFile.pdf, pages)),
        ),
      ),
      children: [
        if (reaches.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: AppSegmentedControl(
              segments: [
                for (final MapEntry(key: reach, value: pages)
                    in reaches.entries)
                  _segmentFor(reach, pages.length),
              ],
              selected: reach,
              onSelected: (reach) => setState(() => _reach = reach),
            ),
          ),
        WhileInSight(
          child: PracticePaper(
            form: form,
            page: pages.first,
            isCovered: _isCovered,
            count: pages.length,
            onChanged: _book.keepForm,
          ),
        ),
        if (pages.length > 1) _Days(pages),
        const SizedBox(height: 10),
        _NamesLine(
          onReset: form.isRenamed
              ? () {
                  HapticFeedback.selectionClick();
                  FocusManager.instance.primaryFocus?.unfocus();
                  _book.keepForm(form.unnamed);
                }
              : null,
        ),
        if (!patients.isEmpty)
          CheckRow(
            icon: Icons.shield_outlined,
            title: '환자 정보 가리기',
            note: _noteFor(patients),
            isOn: _isCovered,
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _isCovered = !_isCovered);
            },
          ),
        const RecordNote('파일은 이 기기에서 만들고, 보낼 곳은 다음에 골라요.', top: 4),
      ],
    );
  });

  AppSegment<FormReach> _segmentFor(FormReach reach, int count) =>
      switch (reach) {
        FormReach.page => const AppSegment(
          value: FormReach.page,
          label: '이 장만',
        ),
        FormReach.practice => AppSegment(
          value: reach,
          label: '이 실습지 $count장',
          semanticLabel: '이 실습지에서 쓴 $count장 모두',
        ),
        FormReach.month => AppSegment(
          value: reach,
          label: '${widget.day.month}월 $count장',
          semanticLabel: '${widget.day.month}월에 쓴 $count장 모두',
        ),
      };

  String _noteFor(PatientWords patients) {
    const most = 3;
    final words = patients.words;
    final named = [
      for (final word in words.take(most)) '‘$word’',
      if (words.length > most) '그 밖에 ${words.length - most}개',
    ].join(', ');
    return _isCovered ? '$named 대신 ○로 적어요' : '$named 그대로 담아요';
  }
}

/// Which days the sheets below one another are of.
class _Days extends StatelessWidget {
  const _Days(this.pages);

  final List<DiaryPage> pages;

  @override
  Widget build(BuildContext context) {
    final days = DutyWords.datesList(pages.map((page) => page.day));
    final text = '$days을 날짜순으로 담아요';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Text(
        AppUtils.keepWords(text),
        semanticsLabel: text,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: context.colors.secondaryText,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.45,
        ),
      ),
    );
  }
}

/// Says that the names on the paper can be written over, with the way back.
class _NamesLine extends StatelessWidget {
  const _NamesLine({required this.onReset});

  /// Null while everything is called what it was in the beginning.
  final VoidCallback? onReset;

  static const _text = '제목과 칸 이름은 눌러서 학교 양식에 맞게 바꿀 수 있어요';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Icon(Icons.edit_outlined, size: 20, color: colors.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              AppUtils.keepWords(_text),
              semanticsLabel: _text,
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                height: 1.45,
              ),
            ),
          ),
          if (onReset case final onReset?) ...[
            const SizedBox(width: 10),
            TrayAction(label: '처음대로', onTap: onReset),
          ],
        ],
      ),
    );
  }
}
