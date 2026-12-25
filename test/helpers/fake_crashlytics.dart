// ignore_for_file: depend_on_referenced_packages

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_crashlytics_platform_interface/firebase_crashlytics_platform_interface.dart';

class _Core extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    for (final app in apps) {
      app.pluginConstants = {
        'plugins.flutter.io/firebase_crashlytics': {
          'isCrashlyticsCollectionEnabled': false,
        },
      };
    }
    return apps;
  }
}

/// Crashlytics with a Firebase app behind it, keeping what is reported to it.
/// A test file installs it once, before anything can report.
class FakeCrashlytics extends FirebaseCrashlyticsPlatform {
  FakeCrashlytics._(FirebaseApp app) : super(appInstance: app);

  /// The errors reported, as they read.
  final reports = <String>[];

  static Future<FakeCrashlytics> install() async {
    TestFirebaseCoreHostApi.setUp(_Core());
    final fake = FakeCrashlytics._(await Firebase.initializeApp());
    FirebaseCrashlyticsPlatform.instance = fake;
    return fake;
  }

  @override
  FirebaseCrashlyticsPlatform setInitialValues({
    required bool isCrashlyticsCollectionEnabled,
  }) => this;

  @override
  bool get isCrashlyticsCollectionEnabled => false;

  @override
  Future<void> recordError({
    required String exception,
    required String information,
    required String? reason,
    bool fatal = false,
    String? buildId,
    List<String> loadingUnits = const [],
    List<Map<String, String>>? stackTraceElements,
  }) async => reports.add(exception);
}
