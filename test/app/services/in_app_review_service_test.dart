import 'package:duty_it/app/services/event/app_event_service.dart';
import 'package:duty_it/app/services/in_app_review_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await GetStorage.init('inAppReview');
    // From the third bookmark on, the time spent in the app is counted.
    await GetStorage('inAppReview').write('bookmark_count', 3);
  });

  test('stops counting time once the app starts over', () async {
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    Get.put(AppEventService());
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
