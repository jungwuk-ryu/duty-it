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
    final colors = context.colors;
    final text = value == null
        ? '제한 없음'
        : AppUtils.formatIsoDate(value!).replaceAll('-', '.');
    return Material(
      color: colors.mutedSurface,
      borderRadius: BorderRadius.circular(12),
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
                    minimumSize: const Size(48, 58),
                    padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
                    alignment: Alignment.centerLeft,
                    foregroundColor: colors.text,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          caption,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.3,
                            color: colors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                text,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: value == null
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                  letterSpacing: -.3,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (value == null)
                              Icon(
                                Icons.calendar_today_outlined,
                                size: 16,
                                color: colors.icon,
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
              color: colors.icon,
              icon: const Icon(Icons.close_rounded, size: 18),
            ),
        ],
      ),
    );
  }
}
