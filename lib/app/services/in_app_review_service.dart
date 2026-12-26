import 'dart:async';

import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/event/events/app_event.dart';
import 'package:duty_it/app/services/event/events/event_bookmark_event.dart';
import 'package:duty_it/app/services/event/app_event_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:in_app_review/in_app_review.dart';

class InAppReviewService extends GetxService with WidgetsBindingObserver {
  static const Duration _timerDuration = Duration(seconds: 10);
  static const String _requestCountKey = "review_req_count";
  static const String _bookmarkCountKey = "bookmark_count";
  static const String _foregroundTimeKey = "foreground_time";

  final InAppReview inAppReview = InAppReview.instance;
  Timer? timer;
  late final LocalBox _box;

  RxInt requestCount = RxInt(0);
  RxInt bookmarkCount = RxInt(0);
  RxInt foregroundTime = RxInt(0);

  WidgetsBinding get binding => WidgetsBinding.instance;
  DateTime? _askedAt;

  /// The system's review dialog has come up in the last minute, so nothing
  /// else should.
  bool get hasJustAsked {
    final askedAt = _askedAt;
    return askedAt != null &&
        DateTime.now().difference(askedAt) < const Duration(minutes: 1);
  }

  bool get isForeground => binding.lifecycleState == AppLifecycleState.resumed;

  @override
  void onInit() async {
    super.onInit();

    if (!await LocalBox.init('inAppReview') || isClosed) return;
    _box = LocalBox('inAppReview');

    binding.addObserver(this);

    requestCount.value = _counter(_requestCountKey);
    bookmarkCount.value = _counter(_bookmarkCountKey);
    foregroundTime.value = _counter(_foregroundTimeKey);

    requestCount.listen((v) => _box.write(_requestCountKey, v));
    bookmarkCount.listen((v) => _box.write(_bookmarkCountKey, v));
    foregroundTime.listen((v) => _box.write(_foregroundTimeKey, v));

    var eventService = Get.find<AppEventService>();
    eventService.addListener(EventBookmarkEvent, _handleEventBookmarkEvent);

    _startTimer();
  }

  int _counter(String key) {
    final value = _box.read<Object?>(key);
    return value is int && value >= 0 ? value : 0;
  }

  @override
  void onClose() {
    binding.removeObserver(this);
    _stopTimer();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (isForeground) {
      _startTimer();
    } else {
      _stopTimer();
    }
  }

  void _handleEventBookmarkEvent(AppEvent e) {
    if (isClosed) return;
    bookmarkCount += 1;
    unawaited(showPopup());
    _startTimer();
  }

  Future<bool> showPopup() async {
    if (isClosed || !_shouldShow()) return false;
    try {
      if (!kIsWeb && !await inAppReview.isAvailable()) return false;
      if (isClosed) return false;
      requestCount++;
      _askedAt = DateTime.now();
      if (!kIsWeb) await inAppReview.requestReview();
      return true;
    } catch (_) {
      // A store or plugin failure must not escape the bookmark listener.
      return false;
    }
  }

  bool _shouldShow() {
    if (kDebugMode) {
      print(
        "${bookmarkCount.value} 북마크, ${requestCount.value}회 요청, ${Duration(seconds: foregroundTime.value).inMinutes}분 사용",
      );
    }

    if (bookmarkCount.value == 3) return true;
    if (requestCount.value == 1 &&
        Duration(seconds: foregroundTime.value).inMinutes > 30 &&
        bookmarkCount.value >= 8) {
      // 북마크 8번 이상, 요청 횟수 1회, 30분 이상 앱 사용
      return true;
    }
    return false;
  }

  void _startTimer() {
    // 북마크 3회 이상, 리뷰 요청 2회 미만일 경우에만 체류시간 측정
    if (bookmarkCount < 3 || requestCount >= 2) {
      _stopTimer();
      return;
    }

    timer?.cancel();

    timer = Timer.periodic(_timerDuration, _timerTick);
  }

  void _stopTimer() {
    timer?.cancel();
    timer = null;
  }

  void _timerTick(Timer t) {
    if (!isForeground) {
      _stopTimer();
      return;
    }

    foregroundTime += _timerDuration.inSeconds;
  }
}
