import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phones know a widget on the home screen by these names. A new version of
/// the app without one of them takes that widget off everyone's home screen.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('Android preserves the app identity, permissions and event links', () {
    expect(
      read('android/app/build.gradle.kts'),
      contains('applicationId = "com.dutyit.app"'),
    );
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    for (final permission in [
      'READ_CALENDAR',
      'WRITE_CALENDAR',
      'POST_NOTIFICATIONS',
    ]) {
      final name = 'android:name="android.permission.$permission"';
      expect(name.allMatches(manifest), hasLength(1), reason: permission);
    }
    for (final path in ['/visitEvent/', '/events/']) {
      expect(manifest, contains('android:pathPrefix="$path"'));
    }
  });

  test('Android keeps the names of its widgets', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final code = read(
      'android/app/src/main/kotlin/com/dutyit/duty_it/app/widgets/'
      'WidgetComponents.kt',
    );
    expect(code, startsWith('package com.dutyit.app.widgets\n'));
    for (final name in [
      'DuitScheduleWidget',
      'DuitNewJobsWidget',
      'DuitDutyWidget',
      'DuitDutyWeeksWidget',
      'DuitDutyMonthWidget',
    ]) {
      expect(manifest, contains('android:name=".widgets.$name"'));
      expect(code, contains('\nclass $name : DuitWidget()'));
    }
  });

  test('iOS app and extension keep sharing the same app group', () {
    expect(
      read('ios/Runner.xcodeproj/project.pbxproj'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = com.dutyit.app;'),
    );
    const group = '<string>group.com.dutyit.app</string>';
    expect(read('ios/DuitWidgets/DuitWidgets.entitlements'), contains(group));
    for (final mode in ['Debug', 'Release']) {
      final path = 'Runner/Runner-$mode.entitlements';
      expect(read('ios/Flutter/$mode.xcconfig'), contains(path));
      final entitlements = read('ios/$path');
      expect(entitlements, contains(group));
      expect(entitlements, contains('<key>aps-environment</key>'));
      expect(entitlements, contains('applinks:www.dutyit.net'));
      expect(entitlements, contains('com.apple.developer.applesignin'));
    }
  });

  test('iOS keeps the names of its widgets', () {
    final code = Directory('ios/Runner/Widgets')
        .listSync()
        .whereType<File>()
        .map((file) => file.readAsStringSync())
        .join('\n');
    expect(code, contains('static let schedule = "DuitScheduleWidget"'));
    expect(code, contains('static let newJobs = "DuitNewJobsWidget"'));
    expect(code, contains('static let duty = "DuitDutyWidget"'));
    expect(
      read('ios/Runner.xcodeproj/project.pbxproj'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = com.dutyit.app.widgets;'),
    );
  });
}
