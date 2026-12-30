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

  /// The calendar date that [formatIsoDate] writes as [text], such as
  /// `2026-12-08`. Null for anything else, a February 30 among it.
  static DateTime? parseIsoDate(String text) {
    final date = DateTime.tryParse('${text}T00:00:00Z');
    return date != null && formatIsoDate(date) == text ? date : null;
  }

  static DateTime endOfMonth(DateTime date) {
    return DateTime(date.year, date.month + 1, 0);
  }

  /// Compare an API event date (stored as a Seoul wall-clock time) to today in KST.
  static int daysUntilKstDate(DateTime date, {DateTime? now}) =>
      kstDaysUntil(date, now: now);

  static bool isHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        uri.hasAuthority &&
        (uri.scheme == 'https' || uri.scheme == 'http');
  }

  /// Korean wraps between any two syllables by default, leaving a word split
  /// over two lines. Joining each word's syllables wraps lines at spaces only.
  static String keepWords(String text) =>
      text.split(' ').map((word) => word.characters.join('\u2060')).join(' ');

  /// A short phrase that goes to the next line as a whole.
  static String keepWhole(String text) =>
      keepWords(text).replaceAll(' ', '\u00A0');

  /// 2025년 00월 00일(일) 형태
  static String formatDateTime(DateTime dt) {
    final mm = dt.month.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    return '${dt.year}년 $mm월 $dd일(${weekDay2Text(dt.weekday)})';
  }

  static bool isSameDay(DateTime dt1, DateTime dt2) {
    return dt1.day == dt2.day && dt1.month == dt2.month && dt1.year == dt2.year;
  }

  /// Starts the app over from the splash, with a new session.
  ///
  /// The splash first comes in as usual, as a stand-in without its binding,
  /// over the old session's screens: they stay on until it is fully in, and
  /// redraw from that session's controllers. Only once they are gone is the
  /// session cleared and the splash itself, which starts the new session, put
  /// in its stand-in's place.
  static Future<void> resetApp({Object? arguments}) async {
    final splash = Get.routeTree.matchRoute(Routes.SPLASH).route!;
    final screens = <TransitionRoute<dynamic>>[];
    Get.key.currentState!.pushAndRemoveUntil(
      GetPageRoute<void>(
        page: splash.page,
        // Named for GetX, so the app is on the splash, but without settings,
        // so analytics counts the splash once.
        routeName: Routes.SPLASH,
        opaque: splash.opaque,
        curve: splash.curve,
        alignment: splash.alignment,
        transition: splash.transition,
        customTransition: splash.customTransition,
        transitionDuration:
            splash.transitionDuration ?? Get.defaultTransitionDuration,
        showCupertinoParallax: splash.showCupertinoParallax,
        popGesture: splash.popGesture,
        gestureWidth: splash.gestureWidth,
        fullscreenDialog: splash.fullscreenDialog,
      ),
      (screen) {
        if (screen is TransitionRoute) screens.add(screen);
        return false;
      },
    );
    // A screen's route completes once all of its widgets are gone.
    await Future.wait([for (final screen in screens) screen.completed]);

    await Get.deleteAll(force: true);
    Get.offAll<void>(
      splash.page,
      routeName: Routes.SPLASH,
      arguments: arguments,
      binding: splash.binding,
      opaque: splash.opaque,
      transition: Transition.noTransition,
      duration: Duration.zero,
    );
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

  static void showSnackBar(
    String content, {
    Widget? mainButton,
    Duration duration = const Duration(seconds: 2),
  }) {
    final context = Get.context;
    // Before the first screen there is nowhere to show it, and GetX would hold
    // back every later one after it.
    if (context == null) return;
    final colors = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Get.showSnackbar(
      GetSnackBar(
        duration: duration,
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
            keepWords(content),
            semanticsLabel: content,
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

  /// Closes the page, sheet or dialog on top, with its [result]. [Get.back]
  /// closes an open snackbar instead, leaving the page and its result behind.
  static void back<T>({T? result}) {
    final navigator = Get.key.currentState;
    if (navigator != null && navigator.canPop()) navigator.pop<T>(result);
  }

  static DateTime startOfMonth(DateTime date) {
    return DateTime(date.year, date.month, 1);
  }

  static String weekDay2Text(int weekDay) {
    final List<String> texts = ['월', '화', '수', '목', '금', '토', '일'];
    return texts[weekDay - 1];
  }
}
