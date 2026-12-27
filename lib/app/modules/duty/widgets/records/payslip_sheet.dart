import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_payslip.dart';
import 'package:duty_it/app/core/duty/duty_payslip_check.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Holds the numbers on a payslip against the roster and finds the ones that
/// differ, with words to ask about them.
class PayslipSheet extends StatefulWidget {
  const PayslipSheet({super.key, required this.month});

  final DateTime month;

  static Future<void> show(BuildContext context, DateTime month) {
    final store = Get.find<DutyStore>();
    final today = AppUtils.calendarDay(
      Get.find<DutySpaceController>().readNow(),
    );
    // Slips come after the month: from this month on, the last one is asked
    // about.
    final last = DateTime.utc(today.year, today.month - 1);
    final asked = DateTime.utc(month.year, month.month);
    return ConditionSheet.show(
      context,
      (_) => PayslipSheet(
        month: asked.isAfter(last) && store.roster.value.hasMonth(last)
            ? last
            : asked,
      ),
    );
  }

  @override
  State<PayslipSheet> createState() => _PayslipSheetState();
}

class _PayslipSheetState extends State<PayslipSheet> {
  final _store = Get.find<DutyStore>();
  late DateTime _month = widget.month;
  late Map<String, String> _typed = _store.payslipOf(_month);

  void _step(int by) {
    _store.savePayslip(_month, _typed);
    setState(() {
      _month = DateTime.utc(_month.year, _month.month + by);
      _typed = _store.payslipOf(_month);
    });
  }

  void _type(PayslipItem item, String text) => setState(() {
    if (text.trim().isEmpty) {
      _typed.remove(item.name);
    } else {
      _typed[item.name] = text;
    }
  });

  @override
  void dispose() {
    _store.savePayslip(_month, _typed);
    super.dispose();
  }

  Future<void> _copy(DutyPayslipCheck check) async {
    await Clipboard.setData(ClipboardData(text: check.question));
    AppUtils.showSnackBar('물어볼 말을 복사했어요');
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final slip = DutyPayslip.of(
      _store.roster.value,
      _month,
      firstDay: _store.payPeriodStart.value,
    );
    final check = DutyPayslipCheck(slip, _month, _typed);
    final different = check.different.length;
    final now = Get.find<DutySpaceController>().readNow();
    final missing = slip.periodDays - slip.knownDays;
    return ConditionSheet(
      title: '급여명세서 맞춰 보기',
      note: '적힌 수를 넣으면 다른 곳만 찾아드려요',
      applyLabel: _typed.isEmpty
          ? '명세서에 적힌 수를 넣어 주세요'
          : different == 0
          ? '다른 곳이 없어요'
          : '다른 $different곳 물어볼 말 복사',
      canApply: different > 0,
      onApply: () => _copy(check),
      children: [
        _MonthRow(month: _month, period: check.period, onStep: _step),
        const SizedBox(height: 10),
        AppSegmentedControl(
          isCompact: true,
          segments: [
            for (final day in const [1, 16, 21, 26])
              AppSegment(value: day, label: '$day일부터'),
          ],
          selected: _store.payPeriodStart.value,
          onSelected: _store.savePayPeriodStart,
        ),
        if (slip.knownDays == 0)
          const RecordNote('이 기간은 근무표가 비어 있어요')
        else if (missing > 0)
          RecordNote('이 기간에 비어 있는 날이 $missing일 있어요. 채우면 더 정확해요')
        else if (slip.to.isAfter(now))
          const RecordNote('아직 끝나지 않은 기간이라 근무표대로 셌어요'),
        const SizedBox(height: 14),
        const _Head(),
        for (final item in PayslipItem.values)
          _ItemRow(
            key: ValueKey((_month, item)),
            item: item,
            check: check,
            typed: _typed[item.name] ?? '',
            onTyped: (text) => _type(item, text),
          ),
        const RecordNote('세는 방법은 병원마다 달라요. 물어볼 때 쓰는 기록이고, 이 기기에만 저장돼요'),
      ],
    );
  });
}

class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.month,
    required this.period,
    required this.onStep,
  });

  final DateTime month;
  final String period;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget arrow(IconData icon, String label, int by) => IconButton(
      tooltip: label,
      onPressed: () => onStep(by),
      icon: Icon(icon, size: 24, color: colors.secondaryText),
      constraints: const BoxConstraints.tightFor(width: 44, height: 44),
    );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${month.year}년 ${month.month}월 급여',
                style: TextStyle(
                  color: colors.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
              Text(
                '$period 근무',
                style: TextStyle(
                  color: colors.muted,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        arrow(Icons.chevron_left_rounded, '이전 달 급여', -1),
        arrow(Icons.chevron_right_rounded, '다음 달 급여', 1),
      ],
    );
  }
}

/// How wide the field for the slip's number is, with its unit.
double _fieldWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(104).clamp(104, 150);

class _Head extends StatelessWidget {
  const _Head();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: context.colors.muted,
      fontSize: 12,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          Expanded(child: Text('내 기록', style: style)),
          SizedBox(
            width: _fieldWidth(context),
            child: Text('명세서', textAlign: TextAlign.end, style: style),
          ),
        ],
      ),
    );
  }
}

class _ItemRow extends StatefulWidget {
  const _ItemRow({
    super.key,
    required this.item,
    required this.check,
    required this.typed,
    required this.onTyped,
  });

  final PayslipItem item;
  final DutyPayslipCheck check;
  final String typed;
  final ValueChanged<String> onTyped;

  @override
  State<_ItemRow> createState() => _ItemRowState();
}

class _ItemRowState extends State<_ItemRow> {
  late final _text = TextEditingController(text: widget.typed);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// What counts toward it.
  String get _about {
    final check = widget.check;
    return switch (widget.item) {
      PayslipItem.nightHours => '밤 10시–아침 6시',
      PayslipItem.overtimeHours =>
        switch (check.slip.days[widget.item]!.length) {
          0 => '기록한 날이 없어요',
          final days => '기록한 $days일',
        },
      _ => check.daysOf(widget.item),
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final item = widget.item;
    final check = widget.check;
    final own =
        '${DutyPayslipCheck.number(check.slip.values[item]!)}${item.unit}';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: '${item.label}  ',
                          children: [
                            TextSpan(
                              text: own,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (_about.isNotEmpty)
                        Text(
                          _about,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(
                width: _fieldWidth(context),
                child: Semantics(
                  label: '명세서에 적힌 ${item.label}',
                  child: TextField(
                    controller: _text,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    textAlign: TextAlign.end,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: widget.onTyped,
                    onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                    decoration: dutyFieldDecoration(context, hint: '–')
                        .copyWith(
                          suffixText: ' ${item.unit}',
                          suffixStyle: TextStyle(
                            color: colors.secondaryText,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                  ),
                ),
              ),
            ],
          ),
          if (!check.isEmpty(item)) _Result(item: item, check: check),
        ],
      ),
    );
  }
}

/// Whether the two agree.
class _Result extends StatelessWidget {
  const _Result({required this.item, required this.check});

  final PayslipItem item;
  final DutyPayslipCheck check;

  @override
  Widget build(BuildContext context) {
    final duty = DutyColors.of(context);
    final difference = check.difference(item);
    final (icon, color, text) = switch (difference) {
      null => (Icons.error_outline_rounded, duty.warnSurfaceInk, '숫자로 넣어 주세요'),
      0 => (Icons.check_rounded, duty.ok, '같아요'),
      final more => (
        Icons.bolt_rounded,
        duty.warnSurfaceInk,
        '명세서가 ${DutyPayslipCheck.number(more.abs())}${item.unit} '
            '${more < 0 ? '적어요' : '많아요'}',
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          spacing: 4,
          children: [
            Icon(icon, size: 17, color: color),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
