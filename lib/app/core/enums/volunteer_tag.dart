/// A chip on a volunteer program about who may join and what it asks.
enum VolunteerTag {
  licenseRequired('LICENSE_REQUIRED', '면허 필요'),
  studentOnly('STUDENT_ONLY', '학생만'),
  nursePreferred('NURSE_PREFERRED', '간호사 우대'),
  studentWelcome('STUDENT_WELCOME', '학생 가능'),
  patientContact('PATIENT_CONTACT', '환자 접촉'),
  online('ONLINE', '비대면');

  const VolunteerTag(this.serverValue, this.displayName);

  final String serverValue;
  final String displayName;

  static VolunteerTag? tryParse(Object? value) {
    for (final tag in values) {
      if (tag.serverValue == value) return tag;
    }
    return null;
  }
}
