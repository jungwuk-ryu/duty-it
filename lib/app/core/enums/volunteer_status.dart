/// Whether a volunteer program takes applications.
enum VolunteerStatus {
  upcoming('UPCOMING', '모집 예정'),
  open('OPEN', '모집 중'),
  closed('CLOSED', '마감'),
  unknown('', '');

  const VolunteerStatus(this.serverValue, this.displayName);

  final String serverValue;
  final String displayName;

  static VolunteerStatus fromServerValue(Object? value) => values.firstWhere(
    (status) => status != unknown && status.serverValue == value,
    orElse: () => unknown,
  );
}
