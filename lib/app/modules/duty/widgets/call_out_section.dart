import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/call_out_entry.dart';
import 'package:duty_it/app/core/duty/duty_day.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/time_field.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:flutter/material.dart';

/// The times called in from a standby. Only those count as work, unless the
/// hospital counts all of it.
class CallOutSection extends StatefulWidget {
  const CallOutSection({
    super.key,
    required this.day,
    required this.type,
    required this.callOuts,
    required this.canAdd,
    required this.onChanged,
  });

  final DateTime day;
  final DutyType type;
  final List<CallOut> callOuts;

  /// Not before the day has come.
  final bool canAdd;
  final ValueChanged<List<CallOut>> onChanged;

  @override
  State<CallOutSection> createState() => _CallOutSectionState();
}

class _CallOutSectionState extends State<CallOutSection> {
  bool _writing = false;
  int? _left;
  int? _returned;
  String? _problem;

  void _save() {
    final (:span, :problem) = readCallOut(
      widget.type,
      left: _left,
      returned: _returned,
      others: widget.callOuts,
    );
    if (span == null) {
      setState(() => _problem = problem);
      return;
    }
    widget.onChanged([...widget.callOuts, span]);
    setState(() {
      _writing = false;
      _left = _returned = _problem = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final type = widget.type;
    final note = TextStyle(
      color: colors.secondaryText,
      fontSize: 14,
      height: 1.5,
    );
    final canAdd =
        widget.canAdd &&
        type.hasTimes &&
        widget.callOuts.length < DutyDay.maxCallOuts;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (type.countsWholeStandby)
            Text(
              '병원 규정대로 대기 ${DutyWords.length(type.length)} 전부를 근무로 세요. '
              '따로 적지 않아도 돼요.',
              style: note,
            )
          else ...[
            if (widget.callOuts.isEmpty)
              Text(
                canAdd
                    ? '불려 나가지 않았으면 대기는 근무로 세지 않아요.'
                    : '불려 나가면 그날 여기서 시간을 적어요.',
                style: note,
              ),
            for (final (index, span) in widget.callOuts.indexed)
              _CallOutRow(
                span: span,
                onDelete: () =>
                    widget.onChanged([...widget.callOuts]..removeAt(index)),
              ),
            if (_writing) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 10,
                children: [
                  Expanded(
                    child: LabeledField(
                      label: '나간 시각',
                      child: TimeField(
                        label: '나간 시각',
                        hint: '21:30',
                        minute: _left,
                        autofocus: true,
                        onChanged: (minute) => setState(() {
                          _left = minute;
                          _problem = null;
                        }),
                      ),
                    ),
                  ),
                  Expanded(
                    child: LabeledField(
                      label: '돌아온 시각',
                      child: TimeField(
                        label: '돌아온 시각',
                        hint: '23:00',
                        minute: _returned,
                        onChanged: (minute) => setState(() {
                          _returned = minute;
                          _problem = null;
                        }),
                      ),
                    ),
                  ),
                ],
              ),
              if (_problem case final problem?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      problem,
                      style: note.copyWith(color: colors.accent),
                    ),
                  ),
                ),
              const SizedBox(height: 10),
              AppNormalButton(text: '적어 두기', onTap: _save),
            ] else if (canAdd) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: DutyCardButton(
                  icon: Icons.call_rounded,
                  label: widget.callOuts.isEmpty ? '불려 나갔어요' : '한 번 더 나갔어요',
                  onTap: () => setState(() => _writing = true),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _CallOutRow extends StatelessWidget {
  const _CallOutRow({required this.span, required this.onDelete});

  final CallOut span;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final times = '${DutyWords.clock(span.start)}–${DutyWords.clock(span.end)}';
    final night = DutyType.nightOverlap(span.start, span.end);
    return Row(
      children: [
        Icon(Icons.call_rounded, size: 18, color: colors.secondaryText),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$times 불려 나감',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.4,
                ),
              ),
              Text(
                [
                  '${DutyWords.length(span.end - span.start)} 근무로 세요',
                  if (night > 0) '야간 ${DutyWords.length(night)}',
                ].join(' · '),
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: '$times 기록 지우기',
          onPressed: onDelete,
          icon: Icon(Icons.close_rounded, size: 20, color: colors.muted),
        ),
      ],
    );
  }
}
