import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// Lets somebody pick a day from [first] to [last] on a calendar of its own.
/// Null if they leave it at that.
Future<DateTime?> askForDay(
  BuildContext context, {
  required String title,
  required DateTime current,
  required DateTime first,
  required DateTime last,
}) async {
  final picked = await showDatePicker(
    context: context,
    initialDate: current.isBefore(first) || current.isAfter(last)
        ? first
        : current,
    firstDate: first,
    lastDate: last,
    helpText: title,
    cancelText: '취소',
    confirmText: '선택',
    builder: (context, child) => Localizations.override(
      context: context,
      locale: const Locale('ko', 'KR'),
      delegates: GlobalMaterialLocalizations.delegates,
      child: child!,
    ),
  );
  return picked == null ? null : AppUtils.calendarDay(picked);
}
