import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Both period filters use the same optional boundaries and date picker.
class DateRangeFilterFields extends StatelessWidget {
  const DateRangeFilterFields({
    super.key,
    required this.label,
    required this.from,
    required this.to,
    required this.onFromChanged,
    required this.onToChanged,
  });

  final String label;
  final DateTime? from;
  final DateTime? to;
  final ValueChanged<DateTime?> onFromChanged;
  final ValueChanged<DateTime?> onToChanged;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final start = _DateBoundary(
        label: '$label 시작일',
        caption: '시작일',
        value: from,
        first: DateTime(2000),
        last: to ?? DateTime(2100, 12, 31),
        onChanged: onFromChanged,
      );
      final end = _DateBoundary(
        label: '$label 종료일',
        caption: '종료일',
        value: to,
        first: from ?? DateTime(2000),
        last: DateTime(2100, 12, 31),
        onChanged: onToChanged,
      );
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (constraints.maxWidth < 320 * scale) {
        return Column(children: [start, const SizedBox(height: 8), end]);
      }
      return Row(
        children: [
          Expanded(child: start),
          const SizedBox(width: 8),
          Expanded(child: end),
        ],
      );
    },
  );
}

class _DateBoundary extends StatelessWidget {
  const _DateBoundary({
    required this.label,
    required this.caption,
    required this.value,
    required this.first,
    required this.last,
    required this.onChanged,
  });

  final String label;
  final String caption;
  final DateTime? value;
  final DateTime first;
  final DateTime last;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final render = context.findRenderObject() as RenderBox;
    final anchor = render.localToGlobal(render.size.center(Offset.zero));
    final today = DateUtils.dateOnly(DateTime.now());
    final preferred = DateUtils.dateOnly(value ?? today);
    final initial = (preferred.isBefore(DateUtils.dateOnly(first))
        ? first
        : preferred.isAfter(DateUtils.dateOnly(last))
        ? last
        : preferred);
    final selected = await showDatePicker(
      context: context,
      anchorPoint: anchor,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
      helpText: label,
      cancelText: '취소',
      confirmText: '선택',
      barrierLabel: '날짜 선택 닫기',
      builder: (context, child) => Localizations.override(
        context: context,
        locale: const Locale('ko', 'KR'),
        delegates: GlobalMaterialLocalizations.delegates,
        child: child!,
      ),
    );
    if (selected != null && context.mounted) onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final text = value == null
        ? '제한 없음'
        : AppUtils.formatIsoDate(value!).replaceAll('-', '.');
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Semantics(
                label: label,
                value: text,
                child: TextButton(
                  onPressed: () => _pick(context),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 68),
                    padding: const EdgeInsets.all(12),
                    alignment: Alignment.centerLeft,
                    foregroundColor: context.colors.text,
                  ),
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          caption,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                text,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                            if (value == null)
                              const Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (value != null)
            IconButton(
              tooltip: '$label 지우기',
              onPressed: () => onChanged(null),
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              color: context.colors.muted,
              icon: const Icon(Icons.close, size: 18),
            ),
        ],
      ),
    );
  }
}
