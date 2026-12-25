import 'sort_option.dart';

enum JobSortingType implements SortOption {
  latest('최신 등록순', '최신순', 'CREATED_AT'),
  closingSoon('마감 임박순', '마감순', 'EXPIRES_AT'),
  salary('급여순', '급여순', 'SALARY'),

  /// Nearest to where the phone is, which only the job list asks for.
  nearest('가까운 순', '가까운순', 'DISTANCE');

  @override
  final String displayName;
  @override
  final String shortName;
  final String field;

  const JobSortingType(this.displayName, this.shortName, this.field);

  bool get needsLocation => this == nearest;

  /// The orders a list without the phone's place offers.
  static final List<JobSortingType> withoutLocation = [
    for (final type in values)
      if (!type.needsLocation) type,
  ];

  static JobSortingType fromName(String name) {
    try {
      return JobSortingType.values.firstWhere(
        (element) => element.name == name,
      );
    } catch (_) {
      return JobSortingType.latest;
    }
  }
}
