import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';

/// One posting of a program on a portal, which people apply through.
class VolunteerSession {
  const VolunteerSession({
    required this.source,
    required this.sourceId,
    required this.title,
    required this.status,
    required this.applyUrl,
    this.recruitStartDate,
    this.recruitEndDate,
    this.activityStartDate,
    this.activityEndDate,
    this.activityStartTime,
    this.activityEndTime,
    this.weekdays = const [],
    this.scheduleText,
    this.place,
    this.recruitCount,
    this.appliedCount,
  });

  final VolunteerSource? source;
  final String sourceId;
  final String title;
  final VolunteerStatus status;
  final String applyUrl;
  final DateTime? recruitStartDate;
  final DateTime? recruitEndDate;
  final DateTime? activityStartDate;
  final DateTime? activityEndDate;

  /// `HH:mm`, as the posting gives it.
  final String? activityStartTime;
  final String? activityEndTime;
  final List<Weekday> weekdays;

  /// How often it runs, in the portal's words ("매주 화요일").
  final String? scheduleText;
  final String? place;
  final int? recruitCount;
  final int? appliedCount;

  bool get isClosed => status == VolunteerStatus.closed;

  factory VolunteerSession.fromJson(Map<String, dynamic> json) =>
      VolunteerSession(
        source: VolunteerSource.tryParse(json['source']),
        sourceId: '${json['sourceId'] ?? ''}',
        title: (json['title'] as String? ?? '').trim(),
        status: VolunteerStatus.fromServerValue(json['status']),
        applyUrl: (json['applyUrl'] as String? ?? '').trim(),
        recruitStartDate: parseVolunteerDate(json['recruitStartDate']),
        recruitEndDate: parseVolunteerDate(json['recruitEndDate']),
        activityStartDate: parseVolunteerDate(json['activityStartDate']),
        activityEndDate: parseVolunteerDate(json['activityEndDate']),
        activityStartTime: _time(json['activityStartTime']),
        activityEndTime: _time(json['activityEndTime']),
        weekdays: parseVolunteerList(json['weekdays'], Weekday.tryParse),
        scheduleText: volunteerText(json['scheduleText']),
        place: volunteerPlace(json['place']),
        recruitCount: (json['recruitCount'] as num?)?.toInt(),
        appliedCount: (json['appliedCount'] as num?)?.toInt(),
      );

  static String? _time(Object? value) {
    if (value is! String) return null;
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(value.trim());
    if (match == null) return null;
    return '${match.group(1)!.padLeft(2, '0')}:${match.group(2)}';
  }
}

/// What AI read out of a program's posting.
class VolunteerAiSummary {
  const VolunteerAiSummary({
    required this.summary,
    required this.details,
    this.eligibilityEvidence,
  });

  final String summary;

  /// Markdown: what volunteers do, who may join, what to bring and get.
  final String details;

  /// The posting's words its eligibility was judged on.
  final String? eligibilityEvidence;

  static VolunteerAiSummary? fromJson(Object? json) {
    if (json is! Map) return null;
    final summary = volunteerText(json['summary']);
    final details = volunteerText(json['details']);
    if (summary == null && details == null) return null;
    return VolunteerAiSummary(
      summary: summary ?? '',
      details: details ?? '',
      eligibilityEvidence: volunteerText(json['eligibilityEvidence']),
    );
  }
}

class VolunteerProgramDetail {
  const VolunteerProgramDetail({
    required this.program,
    this.address,
    this.phone,
    this.content,
    this.contentTruncated = false,
    this.requirements,
    this.targetGroup,
    this.preTraining,
    this.minAge,
    this.maxAge,
    this.gender,
    this.ai,
    this.sessions = const [],
    this.event,
  });

  final VolunteerProgram program;
  final String? address;

  /// The organization's own number, never a person's.
  final String? phone;

  /// The posting's text. Email addresses come masked.
  final String? content;

  /// The portal cut [content] short; the whole of it is behind the session's
  /// link.
  final bool contentTruncated;
  final String? requirements;

  /// Who the volunteers help.
  final String? targetGroup;
  final String? preTraining;
  final int? minAge;
  final int? maxAge;
  final String? gender;
  final VolunteerAiSummary? ai;

  /// Open and upcoming sessions first, the closest deadline first.
  final List<VolunteerSession> sessions;

  /// The DU-IT event this program was posted as.
  final Event? event;

  List<VolunteerSession> get openSessions => [
    for (final session in sessions)
      if (!session.isClosed && session.applyUrl.isNotEmpty) session,
  ];

  VolunteerProgramDetail withProgram(VolunteerProgram program) =>
      VolunteerProgramDetail(
        program: program,
        address: address,
        phone: phone,
        content: content,
        contentTruncated: contentTruncated,
        requirements: requirements,
        targetGroup: targetGroup,
        preTraining: preTraining,
        minAge: minAge,
        maxAge: maxAge,
        gender: gender,
        ai: ai,
        sessions: sessions,
        event: event,
      );

  factory VolunteerProgramDetail.fromJson(Map<String, dynamic> json) =>
      VolunteerProgramDetail(
        program: VolunteerProgram.fromJson(
          Map<String, dynamic>.from(json['summary'] as Map),
        ),
        address: volunteerPlace(json['address']),
        phone: volunteerText(json['phone']),
        content: volunteerText(json['content']),
        contentTruncated: json['contentTruncated'] as bool? ?? false,
        requirements: volunteerText(json['requirements']),
        targetGroup: volunteerText(json['targetGroup']),
        preTraining: volunteerText(json['preTraining']),
        minAge: (json['minAge'] as num?)?.toInt(),
        maxAge: (json['maxAge'] as num?)?.toInt(),
        gender: volunteerText(json['gender']),
        ai: VolunteerAiSummary.fromJson(json['ai']),
        sessions: [
          for (final item in json['sessions'] as List? ?? const [])
            if (item is Map)
              VolunteerSession.fromJson(Map<String, dynamic>.from(item)),
        ],
        event: _event(json['event']),
      );

  // The program stands without its event if the event cannot be read.
  static Event? _event(Object? json) {
    if (json is! Map) return null;
    try {
      return Event.fromJson(Map<String, dynamic>.from(json));
    } catch (_) {
      return null;
    }
  }
}
