import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real tabs, over pages that are empty unless a test brings one, by its
/// index.
class MainTabs extends MainViewController {
  MainTabs([this._own = const {}]);

  final Map<int, Widget> _own;

  @override
  List<Widget> get pages => [
    for (final (index, name) in pageNames.indexed)
      _own[index] ?? SizedBox.expand(key: ValueKey(name)),
  ];

  @override
  // Leaves the links of the system alone.
  // ignore: must_call_super
  void onReady() {}
}

const _analytics = MethodChannel('plugins.flutter.io/firebase_analytics');
const _logEvent =
    'dev.flutter.pigeon.firebase_analytics_platform_interface.FirebaseAnalyticsHostApi.logEvent';

/// Lets the tabs note which of them is opened. Called once for a file.
void mockAnalytics() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    messenger
      ..setMockMethodCallHandler(_analytics, (_) async => null)
      ..setMockMessageHandler(
        _logEvent,
        (_) async => const StandardMessageCodec().encodeMessage([null]),
      );
  });
  tearDownAll(
    () => messenger
      ..setMockMethodCallHandler(_analytics, null)
      ..setMockMessageHandler(_logEvent, null),
  );
}
