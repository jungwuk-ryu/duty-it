/// Who may join a volunteer program.
enum VolunteerEligibility {
  all('ALL', '모두'),
  nursingStudent('NURSING_STUDENT', '간호학생'),
  nurse('NURSE', '간호사');

  const VolunteerEligibility(this.serverValue, this.displayName);

  final String serverValue;
  final String displayName;

  static VolunteerEligibility? tryParse(Object? value) {
    for (final eligibility in values) {
      if (eligibility.serverValue == value) return eligibility;
    }
    return null;
  }
}
