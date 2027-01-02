import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_type_draft.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/modules/account/widgets/account_dialog.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_color_picker.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/stepper_row.dart';
import 'package:duty_it/app/modules/duty/widgets/time_field.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Writes down one duty the way the ward does: its letter, its name, what it
/// stands for and its hours.
class DutyTypeSheet extends StatefulWidget {
  const DutyTypeSheet({super.key, this.type, this.word = ''});

  /// Null for a new one.
  final DutyType? type;

  /// How a new one is written in another calendar, to start from.
  final String word;

  /// Returns the id of the duty made, or null when none was.
  static Future<String?> create(BuildContext context, {String word = ''}) =>
      ConditionSheet.show<String>(context, (_) => DutyTypeSheet(word: word));

  static Future<void> edit(BuildContext context, DutyType type) =>
      ConditionSheet.show<String>(context, (_) => DutyTypeSheet(type: type));

  /// Asks first, since the days that have it lose it. Returns whether it is
  /// gone.
  static Future<bool> delete(BuildContext context, DutyType type) async {
    final store = Get.find<DutyStore>();
    final days = store.roster.value.countOf(type.id);
    final isGone = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .32),
      builder: (dialog) => AccountDialog(
        title: '‘${type.name}’${KoreanParticle.object(type.name)} 지울까요?',
        content: days == 0
            ? '지우면 되돌릴 수 없어요.'
            : '이 근무로 채운 $days일이 빈칸이 되고 되돌릴 수 없어요. '
                  '지난 근무를 남기려면 ‘더는 안 쓰기’를 골라 주세요.',
        actionText: days == 0 ? '지우기' : '$days일과 함께 지우기',
        action: () async {
          store.deleteType(type.id);
          Navigator.of(dialog).pop(true);
          return true;
        },
      ),
    );
    return isGone ?? false;
  }

  @override
  State<DutyTypeSheet> createState() => _DutyTypeSheetState();
}

class _DutyTypeSheetState extends State<DutyTypeSheet> {
  final _store = Get.find<DutyStore>();
  late final _draft = switch (widget.type) {
    final type? => DutyTypeDraft.of(type),
    null => DutyTypeDraft.written(widget.word),
  };
  late final _letter = TextEditingController(text: _draft.letter);
  late final _name = TextEditingController(text: _draft.name);
  final _letterFocus = FocusNode();
  final _nameFocus = FocusNode();
  (DutyTypeField, String)? _problem;

  @override
  void dispose() {
    _letter.dispose();
    _name.dispose();
    _letterFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _problem = null;
  });

  void _fill(DutyTypeIdea idea) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    _change(() => _draft.fill(idea));
    _letter.text = idea.letter;
    _name.text = idea.name;
  }

  void _save() {
    final problem = _draft.problemIn(_store.roster.value);
    if (problem != null) {
      setState(() => _problem = problem);
      switch (problem.$1) {
        case DutyTypeField.letter:
          _letterFocus.requestFocus();
        case DutyTypeField.name:
          _nameFocus.requestFocus();
        case DutyTypeField.kind || DutyTypeField.times:
          FocusScope.of(context).unfocus();
      }
      return;
    }
    final id = widget.type?.id ?? _store.newTypeId();
    _store.saveType(_draft.toType(id));
    Navigator.of(context).pop(id);
  }

  void _archive(DutyType type) {
    _store.saveType(type.archive(archived: !type.archived));
    Navigator.of(context).pop();
  }

  Future<void> _delete(DutyType type) async {
    final isGone = await DutyTypeSheet.delete(context, type);
    if (isGone && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final unexplained = type?.kind == DutyKind.unknown;
    return ConditionSheet(
      title: type == null
          ? '근무 종류 추가'
          : unexplained
          ? "처음 보는 글자 '${type.letter}'"
          : type.name,
      note: type == null
          ? '병동 근무표에 적힌 글자 그대로'
          : unexplained
          ? '어떤 근무인지 한 번만 알려주세요'
          : '이미 채운 날에도 적용',
      applyLabel: type == null ? '추가하기' : '저장하기',
      onApply: _save,
      children: [
        if (type == null) _Ideas(onSelected: _fill),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            SizedBox(
              width: 92,
              child: LabeledField(
                label: '글자',
                child: DutyTextField(
                  label: '근무표에 적힌 글자',
                  controller: _letter,
                  focusNode: _letterFocus,
                  hint: 'M',
                  maxLength: DutyType.maxLetterLength,
                  textAlign: TextAlign.center,
                  onChanged: (text) => _change(() => _draft.letter = text),
                ),
              ),
            ),
            Expanded(
              child: LabeledField(
                label: '이름',
                child: DutyTextField(
                  label: '근무 이름',
                  controller: _name,
                  focusNode: _nameFocus,
                  hint: '중간 근무',
                  maxLength: DutyType.maxNameLength,
                  onChanged: (text) => _change(() => _draft.name = text),
                ),
              ),
            ),
          ],
        ),
        _Problem(_problem, const {DutyTypeField.letter, DutyTypeField.name}),
        if (type == null || !type.isBasic) ...[
          const SizedBox(height: 18),
          LabeledField(
            label: '어떤 근무예요?',
            child: _Kinds(
              selected: _draft.kind,
              onSelected: (kind) => _change(() => _draft.kind = kind),
            ),
          ),
          _Problem(_problem, const {DutyTypeField.kind}),
        ],
        ..._details(),
        if (_draft.kind != null) ...[
          const SizedBox(height: 18),
          LabeledField(
            label: '색',
            child: DutyColorPicker(
              type: _draft.toType(type?.id ?? ''),
              onSelected: (color) => _change(() => _draft.color = color),
            ),
          ),
        ],
        if (type != null && !type.isBasic && !unexplained) ...[
          const SizedBox(height: 14),
          _ShelfButtons(
            type: type,
            isUsed: _store.roster.value.countOf(type.id) > 0,
            onArchive: () => _archive(type),
            onDelete: () => unawaited(_delete(type)),
          ),
        ],
      ],
    );
  }

  /// What only one kind of duty has.
  Iterable<Widget> _details() sync* {
    final kind = _draft.kind;
    if (_draft.hasHours) {
      yield const SizedBox(height: 18);
      yield Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 10,
        children: [
          Expanded(
            child: LabeledField(
              label: '시작',
              child: TimeField(
                label: '시작 시각',
                minute: _draft.start,
                onChanged: (minute) => _change(() => _draft.start = minute),
              ),
            ),
          ),
          Expanded(
            child: LabeledField(
              label: _endsNextDay ? '끝 (다음 날)' : '끝',
              child: TimeField(
                label: _endsNextDay ? '다음 날 끝나는 시각' : '끝나는 시각',
                minute: _draft.end,
                onChanged: (minute) => _change(() => _draft.end = minute),
              ),
            ),
          ),
        ],
      );
      if (_draft.length case final length?) {
        final night = DutyType.nightOverlap(
          _draft.start!,
          _draft.start! + length,
        );
        yield _Note(
          [
            DutyWords.length(length),
            if (night > 0) '22–06시 ${DutyWords.length(night)}',
            if (length > 12 * 60 && kind != DutyKind.call) '12시간 넘게 일하는 근무',
          ].join(' · '),
        );
      }
      yield _Problem(_problem, const {DutyTypeField.times});
    }
    if (kind == DutyKind.call) {
      yield const SizedBox(height: 18);
      yield LabeledField(
        label: '근무로 세는 시간',
        child: AppSegmentedControl(
          segments: const [
            AppSegment(value: false, label: '불려 나간 시간만'),
            AppSegment(value: true, label: '대기 전부'),
          ],
          selected: _draft.countsWholeStandby,
          onSelected: (whole) =>
              _change(() => _draft.countsWholeStandby = whole),
        ),
      );
      yield const _Note('병원 규정대로 선택. 불려 나간 시간은 항상 근무로 계산');
    }
    if (kind == DutyKind.leave) {
      yield const SizedBox(height: 18);
      yield LabeledField(
        label: '연차에서 빠지는 양',
        child: AppSegmentedControl(
          segments: const [
            AppSegment(value: 4, label: '1일'),
            AppSegment(value: 2, label: '0.5일'),
            AppSegment(value: 1, label: '0.25일'),
            AppSegment(value: 0, label: '없음'),
          ],
          selected: _draft.leaveQuarters,
          onSelected: (quarters) =>
              _change(() => _draft.leaveQuarters = quarters),
        ),
      );
    }
    // Only the hospital knows after how many nights it gives a day.
    if (widget.type?.id == 'sl') {
      final nights = _draft.sleepLeaveNights;
      yield const SizedBox(height: 6);
      yield StepperRow(
        title: '생기는 기준',
        note: '한 달 나이트가 이만큼을 넘으면 1일',
        value: nights,
        words: (nights) => nights == null ? '모름' : '$nights개',
        step: 1,
        min: 3,
        max: 15,
        first: 7,
        onChanged: (value) => _change(() => _draft.sleepLeaveNights = value),
      );
    }
  }

  bool get _endsNextDay => switch ((_draft.start, _draft.end)) {
    (final start?, final end?) => end < start,
    _ => false,
  };
}

class _Ideas extends StatelessWidget {
  const _Ideas({required this.onSelected});

  final ValueChanged<DutyTypeIdea> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final idea in DutyTypeDraft.ideas)
            TextButton(
              onPressed: () => onSelected(idea),
              style: TextButton.styleFrom(
                foregroundColor: colors.text,
                side: BorderSide(color: colors.border),
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 13),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  // A button's own style replaces the theme's font.
                  fontFamily: FontFamily.pretendard,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(idea.name),
            ),
        ],
      ),
    );
  }
}

/// What a duty can stand for, in the color it will wear.
class _Kinds extends StatelessWidget {
  const _Kinds({required this.selected, required this.onSelected});

  final DutyKind? selected;
  final ValueChanged<DutyKind> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final kind in DutyKind.values)
          if (kind != DutyKind.unknown)
            RadioSemantics(
              isChosen: kind == selected,
              child: TextButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onSelected(kind);
                },
                style: TextButton.styleFrom(
                  foregroundColor: colors.text,
                  side: BorderSide(
                    color: kind == selected ? colors.text : colors.border,
                    width: kind == selected ? 1.5 : 1,
                  ),
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.fromLTRB(9, 0, 14, 0),
                  shape: const StadiumBorder(),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 7,
                  children: [
                    SizedBox.square(
                      dimension: 22,
                      child: DutyFill(
                        kind: kind,
                        radius: 7,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Text(kind.label),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 7),
    child: Text(
      text,
      style: TextStyle(
        color: context.colors.secondaryText,
        fontSize: 13,
        height: 1.5,
      ),
    ),
  );
}

/// What is wrong with one of [fields], right under them.
class _Problem extends StatelessWidget {
  const _Problem(this.problem, this.fields);

  final (DutyTypeField, String)? problem;
  final Set<DutyTypeField> fields;

  @override
  Widget build(BuildContext context) {
    final problem = this.problem;
    if (problem == null || !fields.contains(problem.$1)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Semantics(
        liveRegion: true,
        child: Text(
          problem.$2,
          style: TextStyle(
            color: context.colors.accent,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            height: 1.45,
          ),
        ),
      ),
    );
  }
}

/// Puts a duty the ward no longer has away, or throws out one somebody made.
class _ShelfButtons extends StatelessWidget {
  const _ShelfButtons({
    required this.type,
    required this.isUsed,
    required this.onArchive,
    required this.onDelete,
  });

  final DutyType type;
  final bool isUsed;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  Widget _button(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color? color,
  }) => TextButton.icon(
    onPressed: onPressed,
    icon: Icon(icon, size: 20),
    label: Text(label),
    style: TextButton.styleFrom(
      foregroundColor: color ?? context.colors.secondaryText,
      padding: const EdgeInsets.only(right: 12),
      minimumSize: const Size(0, 44),
      textStyle: const TextStyle(
        // A button's own style replaces the theme's font.
        fontFamily: FontFamily.pretendard,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final canArchive = type.isBuiltIn || isUsed || type.archived;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          children: [
            if (canArchive)
              _button(
                context,
                icon: type.archived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined,
                label: type.archived ? '다시 쓰기' : '더는 안 쓰기',
                onPressed: onArchive,
              ),
            if (!type.isBuiltIn)
              _button(
                context,
                icon: Icons.delete_outline_rounded,
                label: '지우기',
                onPressed: onDelete,
                color: context.colors.accent,
              ),
          ],
        ),
        if (canArchive && !type.archived)
          const _Note('더는 안 쓰면 칠할 때만 제외. 이미 채운 날은 그대로'),
      ],
    );
  }
}
