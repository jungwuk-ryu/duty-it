import 'sort_option.dart';

enum VolunteerSortingType implements SortOption {
  deadline('마감 임박순', '마감순', 'DEADLINE'),
  latest('최신 등록순', '최신순', 'LATEST');

  @override
  final String displayName;
  @override
  final String shortName;
  final String serverValue;

  const VolunteerSortingType(
    this.displayName,
    this.shortName,
    this.serverValue,
  );

  static VolunteerSortingType fromName(String? name) =>
      values.firstWhere((type) => type.name == name, orElse: () => deadline);
}
