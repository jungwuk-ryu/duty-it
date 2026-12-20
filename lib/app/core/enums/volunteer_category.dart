/// What a volunteer program is about, ordered by how close it sits to
/// nursing work.
enum VolunteerCategory {
  nursing('NURSING', '간호 역량'),
  medicalSite('MEDICAL_SITE', '병원·보건 현장'),
  healthCampaign('HEALTH_CAMPAIGN', '건강 캠페인'),
  care('CARE', '돌봄'),
  other('OTHER', '기타');

  const VolunteerCategory(this.serverValue, this.displayName);

  final String serverValue;
  final String displayName;

  /// What the feed shows when no category is picked.
  static const Set<VolunteerCategory> defaultFeed = {
    nursing,
    medicalSite,
    healthCampaign,
  };

  static VolunteerCategory fromServerValue(Object? value) => values.firstWhere(
    (category) => category.serverValue == value,
    orElse: () => other,
  );
}
