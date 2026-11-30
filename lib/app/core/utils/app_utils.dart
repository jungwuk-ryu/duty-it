import 'package:flutter/material.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:get/get.dart';

class AppUtils {
  AppUtils._();

  /// A date on the calendar, without a device offset or a daylight-saving shift.
  static DateTime calendarDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  /// Calendar dates retain the selected day regardless of the device time zone.
  static String formatIsoDate(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static DateTime endOfMonth(DateTime date) {
    return DateTime(date.year, date.month + 1, 0);
  }

  /// Compare an API event date (stored as a Seoul wall-clock time) to today in KST.
  static int daysUntilKstDate(DateTime date, {DateTime? now}) {
    final kstNow = (now ?? DateTime.now()).toUtc().seoulWallTime;
    final kstDate = date.seoulWallTime;
    final targetDay = DateTime.utc(kstDate.year, kstDate.month, kstDate.day);
    final today = DateTime.utc(kstNow.year, kstNow.month, kstNow.day);
    return targetDay.difference(today).inDays;
  }

  static bool isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || uri.scheme == 'http');
  }

  /// 2025년 00월 00일(일) 형태
  static String formatDateTime(DateTime dt) {
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return '${dt.year}년 $mm월 $dd일(${weekDay2Text(dt.weekday)})';
  }

  static bool isSameDay(DateTime dt1, DateTime dt2) {
    return dt1.day == dt2.day && dt1.month == dt2.month && dt1.year == dt2.year;
  }

  static Future<void> resetApp({Object? arguments}) async {
    await Get.deleteAll(force: true);
    Get.offAllNamed(Routes.SPLASH, arguments: arguments);
  }

  /// Appends the source without decoding the organizer's query: decoding
  /// fails on legacy EUC-KR escapes and merges repeated parameters.
  static Uri setDuitUtmSource(Uri uri) {
    final parts = [
      for (final part in uri.query.split('&'))
        if (part.isNotEmpty && part.split('=').first != 'utm_source') part,
      'utm_source=www.dutyit.net',
    ];
    return uri.replace(query: parts.join('&'));
  }

  static String setDuitUtmSourceString(String uri) {
    final parsed = Uri.tryParse(uri);
    return parsed == null ? uri : setDuitUtmSource(parsed).toString();
  }

  static void showSnackBar(String content, {Widget? mainButton}) {
    final context = Get.context;
    final colors = context?.colors ?? AppPalette.light;
    final dark =
        context != null && Theme.of(context).brightness == Brightness.dark;
    Get.showSnackbar(
      GetSnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor: dark
            ? colors.mutedSurface.withAlpha(240)
            : AppColors.g07.withAlpha(210),
        barBlur: 2,
        borderRadius: 8,
        margin: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        snackPosition: SnackPosition.BOTTOM,
        messageText: Center(
          child: Text(
            content,
            style: TextStyle(
              color: dark ? colors.text : AppColors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
        mainButton: mainButton,
      ),
    );
  }

  static DateTime startOfMonth(DateTime date) {
    return DateTime(date.year, date.month, 1);
  }

  static String weekDay2Text(int weekDay) {
    final List<String> texts = ['월', '화', '수', '목', '금', '토', '일'];
    return texts[weekDay - 1];
  }
}
