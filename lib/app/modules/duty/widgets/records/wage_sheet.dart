import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_pay.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/records/won_field.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Asks what the person earns, to work out what nights and holidays add. It
/// never leaves the phone.
class WageSheet extends StatefulWidget {
  const WageSheet({super.key, required this.month});

  /// The month the amount is shown for while it is typed.
  final DateTime month;

  static Future<void> show(BuildContext context, DateTime month) =>
      ConditionSheet.show(context, (_) => WageSheet(month: month));

  @override
  State<WageSheet> createState() => _WageSheetState();
}

class _WageSheetState extends State<WageSheet> {
  final _store = Get.find<DutyStore>();
  late final DutyWage _saved = _store.wage.value;
  late bool _byHour = _saved.hourlyWon != null;
  late int? _monthly = _saved.monthlyWon;
  late int? _hourly = _saved.hourlyWon;
  late int? _perNight = _saved.nightAllowanceWon == 0
      ? null
      : _saved.nightAllowanceWon;
  late final Map<String, int> _perStandby = {..._saved.standbyAllowanceWon};

  /// The standbys of the ward, each with a sum of its own.
  late final List<DutyType> _standbys = [
    for (final type in _store.roster.value.usable)
      if (type.kind == DutyKind.call) type,
  ];

  bool get _hasSaved => _saved.perHour != null;

  DutyWage get _wage => DutyWage(
    monthlyWon: _monthly,
    // The other way of saying it is kept, but does not count.
    hourlyWon: _byHour ? _hourly : null,
    nightAllowanceWon: _perNight ?? 0,
    standbyAllowanceWon: {
      for (final MapEntry(:key, :value) in _perStandby.entries)
        if (value > 0) key: value,
    },
  );

  bool get _isFilled => ((_byHour ? _hourly : _monthly) ?? 0) > 0;

  void _save() {
    _store.saveWage(_wage);
    Navigator.of(context).pop();
  }

  void _clear() {
    _store.saveWage(const DutyWage());
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final wage = _wage;
    final pay = DutyExtraPay.of(
      _store.roster.value,
      widget.month,
      wage: wage,
    ).extraWon(wage);
    return ConditionSheet(
      title: '급여 기준',
      note: '수당 계산에만 써요. 이 기기에만 저장돼요',
      trailing: _hasSaved
          ? TextButton(
              onPressed: _clear,
              style: TextButton.styleFrom(foregroundColor: colors.muted),
              child: const Text('지우기'),
            )
          : null,
      applyLabel: '저장하기',
      canApply: _isFilled,
      onApply: _save,
      children: [
        AppSegmentedControl(
          segments: const [
            AppSegment(value: false, label: '월 통상임금으로'),
            AppSegment(value: true, label: '시급을 알아요'),
          ],
          selected: _byHour,
          onSelected: (value) => setState(() => _byHour = value),
        ),
        const SizedBox(height: 14),
        if (_byHour) ...[
          LabeledField(
            label: '통상시급',
            child: WonField(
              key: const ValueKey('hour'),
              label: '통상시급',
              won: _hourly,
              digits: 6,
              onChanged: (won) => setState(() => _hourly = won),
            ),
          ),
          const RecordNote('급여명세서에 적힌 통상시급을 그대로 넣어요', top: 8),
        ] else ...[
          LabeledField(
            label: '월 통상임금',
            child: WonField(
              key: const ValueKey('month'),
              label: '월 통상임금',
              won: _monthly,
              onChanged: (won) => setState(() => _monthly = won),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              wage.perHour == null || !_isFilled
                  ? '209시간으로 나눠 시급을 구해요'
                  : '÷ ${DutyWage.monthlyHours}시간 = 통상시급 '
                        '${DutyWords.grouped(wage.perHour!)}원',
              style: TextStyle(
                color: colors.text,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
          const RecordNote(
            '기본급에 매달 똑같이 받는 수당을 더하고, 정기상여금은 12로 나눠 더해요. '
            '식대 같은 실비는 빼요',
            top: 4,
          ),
        ],
        const SizedBox(height: 18),
        LabeledField(
          label: '병원 나이트 수당, 1번에',
          child: WonField(
            label: '나이트 1번에 받는 병원 수당',
            won: _perNight,
            hint: '없으면 비워 두세요',
            digits: 7,
            onChanged: (won) => setState(() => _perNight = won),
          ),
        ),
        for (final type in _standbys) ...[
          const SizedBox(height: 14),
          LabeledField(
            label: '${type.name} 수당, 1번에',
            child: WonField(
              label: '${type.name} 1번에 받는 수당',
              won: _perStandby[type.id],
              hint: '없으면 비워 두세요',
              digits: 7,
              onChanged: (won) =>
                  setState(() => _perStandby[type.id] = won ?? 0),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: colors.mutedSurface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_isFilled && pay != null)
                Text(
                  '${widget.month.month}월 예상 가산 ${DutyWords.aboutWon(pay)}',
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.5,
                  ),
                ),
              const RecordNote(
                '밤 10시부터 아침 6시까지와 휴일 8시간까지는 시급의 50%, 휴일에 8시간을 '
                '넘기면 100%를 더해요. 근로기준법 기준이고, 병원 규정에 따라 다를 수 있어요',
                top: 0,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
