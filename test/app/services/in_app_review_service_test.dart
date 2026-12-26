import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/event/app_event_service.dart';
import 'package:duty_it/app/services/in_app_review_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await LocalBox.init('inAppReview');
    await LocalBox('inAppReview').erase();
    // From the third bookmark on, the time spent in the app is counted.
    await LocalBox('inAppReview').write('bookmark_count', 3);
    Get.put(AppEventService());
  });

  tearDown(() async {
    await Get.deleteAll(force: true);
    Get.reset();
  });

  test('a malformed counter does not prevent the others loading', () async {
    final box = LocalBox('inAppReview');
    await box.write('review_req_count', '1');
    await box.write('foreground_time', -2);
    final service = Get.put(InAppReviewService());
    await pumpEventQueue();

    expect(service.requestCount.value, 0);
    expect(service.foregroundTime.value, 0);
    expect(service.bookmarkCount.value, 3);
    expect(box.read('review_req_count'), '1');
  });

  test('review plugin failures stay inside the optional prompt', () async {
    const channel = MethodChannel('dev.britannio.in_app_review');
    final messenger = binding.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    var requests = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'isAvailable') return true;
      requests++;
      throw PlatformException(code: 'store unavailable');
    });
    final service = Get.put(InAppReviewService());
    await pumpEventQueue();

    expect(await service.showPopup(), isFalse);
    expect(requests, 1);
  });

  test('stops counting time once the app starts over', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final service = Get.put(InAppReviewService());
    await pumpEventQueue();
    expect(service.timer?.isActive, isTrue);

    await Get.deleteAll(force: true);
    expect(service.timer, isNull);

    // The app coming back starts only the timer of the service in use.
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(service.timer, isNull);
  });
}
