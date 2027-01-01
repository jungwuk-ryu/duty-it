// ignore_for_file: invalid_annotation_target

import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import 'dart:convert';

part 'app_notification.freezed.dart';
part 'app_notification.g.dart';

AppNotification appNotificationFromJson(String str) =>
    AppNotification.fromJson(json.decode(str));

String appNotificationToJson(AppNotification data) =>
    json.encode(data.toJson());

@freezed
abstract class AppNotification with _$AppNotification {
  const factory AppNotification({
    required int id,
    required String type,
    required bool isRead,
    @JsonKey(readValue: _readEvent) Event? event,
    @JsonKey(readValue: _readJobPosting) JobPosting? jobPosting,

    /// The volunteer program the alarm is about. The server sends these only
    /// to apps that ask for them.
    @JsonKey(
      readValue: _readVolunteerProgram,
      fromJson: _volunteerProgramFromJson,
      includeToJson: false,
    )
    VolunteerProgram? volunteerProgram,

    /// The condition it matched, as the user set it: the keyword, host, event
    /// type or company. Alarms from before the server sent it have none.
    String? subscriptionLabel,

    /// The server's own words, for a kind the app does not know and for what
    /// only the server can tell, such as what changed.
    String? title,
    String? body,

    /// The page of the app to open, ahead of any posting it is about.
    String? link,
    DateTime? createdAt,
  }) = _AppNotification;

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      _$AppNotificationFromJson(json);
}

Object? _readEvent(Map json, String key) {
  final value = json[key];
  if (value != null) return value;

  final target = json['target'];
  if (target is Map) return target['event'];

  return null;
}

Object? _readJobPosting(Map json, String key) {
  final value = json[key];
  if (value != null) return value;

  final target = json['target'];
  if (target is Map) return target['jobPosting'];

  return null;
}

Object? _readVolunteerProgram(Map json, String key) {
  final value = json[key];
  if (value != null) return value;

  final target = json['target'];
  if (target is Map) return target['volunteerProgram'];

  return null;
}

VolunteerProgram? _volunteerProgramFromJson(Object? json) => json is Map
    ? VolunteerProgram.fromJson(Map<String, dynamic>.from(json))
    : null;
