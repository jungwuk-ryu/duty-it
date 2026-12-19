import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/core/models/volunteer_program.dart';

/// An organization that posts volunteer programs.
class VolunteerOrganization {
  const VolunteerOrganization({
    required this.id,
    required this.name,
    this.region,
    this.sigungu,
    this.openProgramCount = 0,
    this.programCount = 0,
  });

  final int id;
  final String name;
  final WorkRegion? region;
  final String? sigungu;

  /// Programs taking applications now or soon.
  final int openProgramCount;

  /// Every program, past ones included.
  final int programCount;

  factory VolunteerOrganization.fromJson(Map<String, dynamic> json) =>
      VolunteerOrganization(
        id: (json['id'] as num).toInt(),
        name: (json['name'] as String? ?? '').trim(),
        region: parseWorkRegion(json['region']),
        sigungu: volunteerText(json['sigungu']),
        openProgramCount: (json['openProgramCount'] as num?)?.toInt() ?? 0,
        programCount: (json['programCount'] as num?)?.toInt() ?? 0,
      );
}

class VolunteerOrganizationDetail {
  const VolunteerOrganizationDetail({
    required this.organization,
    required this.programs,
    this.subscriptionId,
  });

  final VolunteerOrganization organization;

  /// Open and upcoming programs first, then the most recent.
  final List<VolunteerProgram> programs;

  /// The person's alert for this organization's new programs.
  final int? subscriptionId;

  factory VolunteerOrganizationDetail.fromJson(Map<String, dynamic> json) =>
      VolunteerOrganizationDetail(
        organization: VolunteerOrganization.fromJson(
          Map<String, dynamic>.from(json['organization'] as Map),
        ),
        subscriptionId: (json['subscriptionId'] as num?)?.toInt(),
        programs: [
          for (final item in json['programs'] as List? ?? const [])
            if (item is Map)
              VolunteerProgram.fromJson(Map<String, dynamic>.from(item)),
        ],
      );
}
