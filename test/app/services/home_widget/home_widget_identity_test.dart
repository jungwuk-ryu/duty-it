import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phones know a widget on the home screen by these names. A new version of
/// the app without one of them takes that widget off everyone's home screen.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('Android keeps the names of its widgets', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    final code = read(
      'android/app/src/main/kotlin/com/dutyit/duty_it/app/widgets/'
      'WidgetComponents.kt',
    );
    expect(read('android/app/build.gradle.kts'), contains('"com.dutyit.app"'));
    expect(code, startsWith('package com.dutyit.app.widgets\n'));
    for (final name in ['DuitScheduleWidget', 'DuitNewJobsWidget']) {
      expect(manifest, contains('android:name=".widgets.$name"'));
      expect(code, contains('\nclass $name : DuitWidget()'));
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
    expect(
      read('ios/Runner.xcodeproj/project.pbxproj'),
      contains('PRODUCT_BUNDLE_IDENTIFIER = com.dutyit.app.widgets;'),
    );
  });
}
