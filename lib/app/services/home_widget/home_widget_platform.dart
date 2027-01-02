import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// The home-screen widgets the app has.
enum HomeWidgetKind {
  duty('duty', '내 근무'),
  dDay('d_day', '디데이'),
  together('together', '같이 쉬는 날'),
  schedule('schedule', '내 일정'),
  newJobs('new_jobs', '새 공고');

  const HomeWidgetKind(this.code, this.displayName);

  /// Its name to the native side, in links and in analytics.
  final String code;
  final String displayName;

  static HomeWidgetKind? fromCode(Object? code) {
    for (final kind in values) {
      if (kind.code == code) return kind;
    }
    return null;
  }
}

/// How large a widget is, for a kind that says something else at each size.
/// The ones for a locked iPhone count as one.
enum HomeWidgetSize { small, medium, large, lock }

/// A widget on the home screen: which, and at what size.
typedef InstalledWidget = ({HomeWidgetKind kind, String size});

/// The native side of the home-screen widgets.
///
/// Widgets run without the app, so it leaves them files: the duties, what
/// stands under them and the paper they lie on, the D-day, the days off with
/// friends and the bookmarks to count down to, and the settings they load
/// postings with. No file holds a login or anything that leads to one.
class HomeWidgetPlatform {
  HomeWidgetPlatform({
    MethodChannel? channel,
    TargetPlatform? platform,
    Future<Directory> Function()? androidDirectory,
  }) : _channel = channel ?? const MethodChannel(channelName),
       _platform = platform ?? defaultTargetPlatform,
       _androidDirectory = androidDirectory ?? _noBackupDirectory;

  static const channelName = 'com.dutyit.app/widgets';
  static const _timeout = Duration(seconds: 5);

  final MethodChannel _channel;
  final TargetPlatform _platform;
  final Future<Directory> Function() _androidDirectory;

  bool get isSupported =>
      !kIsWeb &&
      (_platform == TargetPlatform.iOS || _platform == TargetPlatform.android);

  /// Whether something can stay among the phone's notifications.
  bool get hasNotices => _platform == TargetPlatform.android;

  /// False if the phone could not keep it, as when it has no room left.
  Future<bool> saveSchedule(Map<String, Object?> schedule) =>
      _save('schedule', schedule);

  Future<bool> saveSettings(Map<String, Object?> settings) =>
      _save('settings', settings);

  Future<bool> saveDuties(Map<String, Object?> duties) => _save('duty', duties);

  Future<bool> saveTogether(Map<String, Object?> together) =>
      _save('together', together);

  Future<bool> saveDDay(Map<String, Object?> dDay) => _save('d_day', dDay);

  Future<bool> saveUnderDuties(Map<String, Object?> underDuties) =>
      _save('under_duty', underDuties);

  Future<bool> savePaper(Map<String, Object?> paper) => _save('paper', paper);

  /// iOS keeps the files where only native code can find them. On Android
  /// the job that runs without the app has no channel of ours, so Dart
  /// writes them itself; the widgets read them again when told, or at their
  /// next update.
  Future<bool> _save(String name, Map<String, Object?> value) async {
    if (!isSupported) return false;
    final text = jsonEncode(value);
    try {
      if (_platform == TargetPlatform.android) {
        final directory = await _androidDirectory().timeout(_timeout);
        await directory.create(recursive: true);
        // A widget may be reading: the file changes in one step.
        final written = File('${directory.path}/$name.json.tmp');
        // A headless refresh and the app can run in separate isolates.
        // Never open the other writer's temp file with truncation.
        if (await written.exists()) {
          final age = DateTime.now().difference(await written.lastModified());
          if (age.abs() < const Duration(minutes: 5)) return false;
          await written.delete();
        }
        await written.create(exclusive: true);
        try {
          await written.writeAsString(text, flush: true);
          await written.rename('${directory.path}/$name.json');
        } on FileSystemException {
          await written.delete();
          return false;
        }
        await _send<void>('reload', {'file': name});
      } else {
        await _channel
            .invokeMethod<void>('save', {'file': name, 'text': text})
            .timeout(_timeout);
      }
      return true;
    } on Exception {
      // A directory may be unavailable, or the widget bridge unresponsive.
      return false;
    }
  }

  static Future<Directory> _noBackupDirectory() async {
    final support = await getApplicationSupportDirectory();
    return Directory('${support.parent.path}/no_backup/home_widget');
  }

  /// The job list showed every posting from [regions] and [facilities] as it
  /// was at [at]; both are codes, empty for all of them.
  Future<void> jobsSeen({
    required DateTime at,
    required String regions,
    required String facilities,
  }) => _send<void>('jobsSeen', {
    'at': at.toUtc().toIso8601String(),
    'regions': regions,
    'facilities': facilities,
  });

  /// The widgets on the home screen now, or null if the system won't say.
  Future<List<InstalledWidget>?> installed() async {
    final values = await _send<List<Object?>>('installed');
    if (values == null) return null;
    return [
      for (final value in values)
        if (value is Map)
          if (HomeWidgetKind.fromCode(value['kind']) case final kind?)
            (kind: kind, size: '${value['size']}'),
    ];
  }

  /// Whether a widget can lie on a paper here. Before Android 12 it cannot be
  /// given colors of its own.
  Future<bool> takesPaper() async =>
      _platform == TargetPlatform.iOS ||
      (await _send<bool>('takesPaper') ?? false);

  /// Whether the phone's settings keep the duty out of its notifications.
  Future<bool> isNoticeBlocked() async =>
      await _send<bool>('isNoticeBlocked') ?? false;

  /// Opens the page of the phone's settings that lets it in.
  Future<void> openNoticeSettings() => _send<void>('openNoticeSettings');

  /// Whether the app can ask the system to add a widget, as some Android
  /// launchers let it.
  Future<bool> canPin() async => await _send<bool>('canPin') ?? false;

  /// Asks the system to add a widget; it shows the person its own dialog.
  Future<bool> pin(
    HomeWidgetKind kind, {
    HomeWidgetSize? size,
    String regions = '',
    String facilities = '',
  }) async =>
      await _send<bool>('pin', {
        'kind': kind.code,
        'size': ?size?.name,
        'regions': regions,
        'facilities': facilities,
      }) ??
      false;

  Future<T?> _send<T>(String method, [Object? arguments]) async {
    if (!isSupported) return null;
    try {
      final value = await _channel
          .invokeMethod<Object?>(method, arguments)
          .timeout(_timeout);
      return value is T ? value : null;
    } on Exception {
      return null;
    }
  }
}
