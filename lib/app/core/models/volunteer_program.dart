import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/volunteer_source.dart';
import 'package:duty_it/app/core/enums/volunteer_status.dart';
import 'package:duty_it/app/core/enums/volunteer_tag.dart';
import 'package:duty_it/app/core/enums/volunteer_time_slot.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/cursor_page_info.dart';

/// The organization behind a volunteer program.
class VolunteerOrganizationRef {
  const VolunteerOrganizationRef({required this.id, required this.name});

  final int id;
  final String name;

  factory VolunteerOrganizationRef.fromJson(Map<String, dynamic> json) =>
      VolunteerOrganizationRef(
        id: (json['id'] as num).toInt(),
        name: (json['name'] as String? ?? '').trim(),
      );
}

/// One volunteer card: a program with its sessions and the same posting
/// from several portals folded together.
class VolunteerProgram {
  const VolunteerProgram({
    required this.id,
    required this.title,
    required this.organization,
    required this.category,
    required this.status,
    this.region,
    this.sigungu,
    this.place,
    this.recruitStartDate,
    this.recruitEndDate,
    this.activityStartDate,
    this.activityEndDate,
    this.weekdays = const [],
    this.timeSlots = const [],
    this.recruitCount,
    this.appliedCount,
    this.openSessionCount = 0,
    this.tags = const [],
    this.eligibleFor = const [],
    this.sources = const [],
    this.summary,
    this.thumbnail,
    this.eventId,
    this.lastPostedAt,
    this.isBookmarked = false,
  });

  final int id;
  final String title;
  final VolunteerOrganizationRef organization;
  final VolunteerCategory category;
  final VolunteerStatus status;
  final WorkRegion? region;
  final String? sigungu;
  final String? place;

  /// Calendar days in Korea, held at midnight UTC.
  final DateTime? recruitStartDate;
  final DateTime? recruitEndDate;
  final DateTime? activityStartDate;
  final DateTime? activityEndDate;

  /// Empty when the posting does not say.
  final List<Weekday> weekdays;
  final List<VolunteerTimeSlot> timeSlots;
  final int? recruitCount;
  final int? appliedCount;

  /// Sessions open now or soon.
  final int openSessionCount;
  final List<VolunteerTag> tags;
  final List<VolunteerEligibility> eligibleFor;
  final List<VolunteerSource> sources;

  /// A one-line summary written by AI, once there is one.
  final String? summary;
  final String? thumbnail;

  /// The DU-IT event this program was posted as.
  final int? eventId;
  final DateTime? lastPostedAt;
  final bool isBookmarked;

  bool get isOnline => tags.contains(VolunteerTag.online);

  VolunteerProgram copyWith({bool? isBookmarked}) => VolunteerProgram(
    id: id,
    title: title,
    organization: organization,
    category: category,
    status: status,
    region: region,
    sigungu: sigungu,
    place: place,
    recruitStartDate: recruitStartDate,
    recruitEndDate: recruitEndDate,
    activityStartDate: activityStartDate,
    activityEndDate: activityEndDate,
    weekdays: weekdays,
    timeSlots: timeSlots,
    recruitCount: recruitCount,
    appliedCount: appliedCount,
    openSessionCount: openSessionCount,
    tags: tags,
    eligibleFor: eligibleFor,
    sources: sources,
    summary: summary,
    thumbnail: thumbnail,
    eventId: eventId,
    lastPostedAt: lastPostedAt,
    isBookmarked: isBookmarked ?? this.isBookmarked,
  );

  factory VolunteerProgram.fromJson(Map<String, dynamic> json) =>
      VolunteerProgram(
        id: (json['id'] as num).toInt(),
        title: (json['title'] as String? ?? '').trim(),
        organization: VolunteerOrganizationRef.fromJson(
          Map<String, dynamic>.from(json['organization'] as Map),
        ),
        category: VolunteerCategory.fromServerValue(json['category']),
        status: VolunteerStatus.fromServerValue(json['status']),
        region: parseWorkRegion(json['region']),
        sigungu: volunteerText(json['sigungu']),
        place: volunteerPlace(json['place']),
        recruitStartDate: parseVolunteerDate(json['recruitStartDate']),
        recruitEndDate: parseVolunteerDate(json['recruitEndDate']),
        activityStartDate: parseVolunteerDate(json['activityStartDate']),
        activityEndDate: parseVolunteerDate(json['activityEndDate']),
        weekdays: parseVolunteerList(json['weekdays'], Weekday.tryParse),
        timeSlots: parseVolunteerList(
          json['timeSlots'],
          VolunteerTimeSlot.tryParse,
        ),
        recruitCount: (json['recruitCount'] as num?)?.toInt(),
        appliedCount: (json['appliedCount'] as num?)?.toInt(),
        openSessionCount: (json['openSessionCount'] as num?)?.toInt() ?? 0,
        tags: parseVolunteerList(json['tags'], VolunteerTag.tryParse),
        eligibleFor: parseVolunteerList(
          json['eligibleFor'],
          VolunteerEligibility.tryParse,
        ),
        sources: parseVolunteerList(json['sources'], VolunteerSource.tryParse),
        summary: volunteerText(json['summary']),
        thumbnail: volunteerText(json['thumbnail']),
        eventId: (json['eventId'] as num?)?.toInt(),
        lastPostedAt: DateTime.tryParse(json['lastPostedAt'] as String? ?? ''),
        isBookmarked: json['isBookmarked'] as bool? ?? false,
      );
}

/// A page of volunteer cards and where the next one starts.
class VolunteerProgramPage {
  const VolunteerProgramPage({required this.programs, required this.pageInfo});

  final List<VolunteerProgram> programs;
  final CursorPageInfo pageInfo;

  factory VolunteerProgramPage.fromJson(Map<String, dynamic> json) =>
      VolunteerProgramPage(
        programs: [
          for (final item in json['content'] as List? ?? const [])
            if (item is Map)
              VolunteerProgram.fromJson(Map<String, dynamic>.from(item)),
        ],
        pageInfo: CursorPageInfo.fromJson(
          Map<String, dynamic>.from(json['pageInfo'] as Map),
        ),
      );
}

/// A server date (`yyyy-MM-dd`) as its calendar day, held at midnight UTC.
DateTime? parseVolunteerDate(Object? value) {
  if (value is! String) return null;
  final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
  if (match == null) return null;
  return DateTime.utc(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
  );
}

/// The values the app knows, leaving out any a newer server adds.
List<T> parseVolunteerList<T>(Object? value, T? Function(Object?) parse) => [
  if (value is List)
    for (final item in value)
      if (parse(item) case final parsed?) parsed,
];

/// Text worth showing: trimmed, and null when blank.
String? volunteerText(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// A place or an address without the label of the portal's map button after it,
/// "한빛요양원 지도보기". Where there is nothing but the label, "수요처 지도",
/// there is no address.
String? volunteerPlace(Object? value) =>
    volunteerText(volunteerText(value)?.replaceFirst(_mapButton, ''));

final _mapButton = RegExp(r'\s*(?:지도\s?보기|수요처\s?지도)$');

WorkRegion? parseWorkRegion(Object? value) {
  if (value is! String || value.isEmpty) return null;
  for (final region in WorkRegion.values) {
    if (region != WorkRegion.unknown && region.name.toUpperCase() == value) {
      return region;
    }
  }
  return null;
}
