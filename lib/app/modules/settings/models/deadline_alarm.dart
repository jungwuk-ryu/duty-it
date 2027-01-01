import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:flutter/foundation.dart';

/// When someone hears of the deadlines of what they bookmarked.
@immutable
class DeadlineAlarmSettings {
  const DeadlineAlarmSettings({
    required this.daysBefore,
    required this.hour,
    required this.applicationStart,
    required this.postingChanged,
  });

  factory DeadlineAlarmSettings.fromJson(Map<String, dynamic> json) =>
      DeadlineAlarmSettings(
        daysBefore: {...(json['daysBefore'] as List).cast<int>()},
        hour: json['hour'] as int,
        applicationStart: json['applicationStart'] as bool,
        postingChanged: json['postingChanged'] as bool,
      );

  /// What the server lets them choose from.
  static const days = [7, 3, 1, 0];
  static const hours = [9, 12, 20];

  /// Without any, deadlines are not told.
  final Set<int> daysBefore;
  final int hour;

  /// Whether they hear of it on the day applications open.
  final bool applicationStart;

  /// Whether they hear of a deadline moved, or of other conditions to apply.
  final bool postingChanged;

  Map<String, dynamic> toJson() => {
    'daysBefore': daysBefore.toList(),
    'hour': hour,
    'applicationStart': applicationStart,
    'postingChanged': postingChanged,
  };

  DeadlineAlarmSettings copyWith({
    Set<int>? daysBefore,
    int? hour,
    bool? applicationStart,
    bool? postingChanged,
  }) => DeadlineAlarmSettings(
    daysBefore: daysBefore ?? this.daysBefore,
    hour: hour ?? this.hour,
    applicationStart: applicationStart ?? this.applicationStart,
    postingChanged: postingChanged ?? this.postingChanged,
  );

  static String dayName(int daysBefore) => switch (daysBefore) {
    0 => '당일',
    1 => '하루 전',
    7 => '일주일 전',
    _ => '$daysBefore일 전',
  };

  static String hourName(int hour) => switch (hour) {
    9 => '아침 9시',
    12 => '낮 12시',
    20 => '저녁 8시',
    _ => hour < 12 ? '오전 $hour시' : '오후 ${hour - 12}시',
  };

  /// As in "3일 전·하루 전 아침 9시".
  String get summary {
    if (daysBefore.isNotEmpty) {
      final farthestFirst = daysBefore.toList()..sort((a, b) => b - a);
      return '${farthestFirst.map(dayName).join('·')} ${hourName(hour)}';
    }
    return switch ((applicationStart, postingChanged)) {
      (true, true) => '접수가 시작되거나 공고가 바뀔 때만',
      (true, false) => '접수가 시작될 때만',
      (false, true) => '공고가 바뀔 때만',
      (false, false) => '꺼져 있어요',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is DeadlineAlarmSettings &&
      setEquals(other.daysBefore, daysBefore) &&
      other.hour == hour &&
      other.applicationStart == applicationStart &&
      other.postingChanged == postingChanged;

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(daysBefore),
    hour,
    applicationStart,
    postingChanged,
  );
}

/// An alarm that comes by the settings and bookmarks as they are.
class UpcomingDeadlineAlarm {
  const UpcomingDeadlineAlarm({
    required this.at,
    required this.title,
    required this.body,
    required this.push,
  });

  factory UpcomingDeadlineAlarm.fromJson(Map<String, dynamic> json) {
    final target = json['target'] as Map<String, dynamic>;
    final id = target['id'] as int;
    return UpcomingDeadlineAlarm(
      at: parseEventTimestamp(json['at'] as String)!.seoulWallTime,
      title: json['title'] as String,
      body: json['body'] as String,
      push: switch ((target['targetType'], json['kind'])) {
        ('EVENT', _) => {'eventId': id},
        // What follows from applying, which has a page of its own.
        ('JOB_POSTING', 'DOCUMENT_RESULT' || 'INTERVIEW' || 'FINAL_RESULT') => {
          'link': '/job-applications/$id',
          'jobPostingId': id,
        },
        ('JOB_POSTING', _) => {'jobPostingId': id},
        ('VOLUNTEER_PROGRAM', _) => {'volunteerProgramId': id},
        _ => const {},
      },
    );
  }

  /// Korean wall time.
  final DateTime at;

  /// The event or the place that hires, and what about it.
  final String title;
  final String body;

  /// What its push will carry to open.
  final Map<String, dynamic> push;
}
