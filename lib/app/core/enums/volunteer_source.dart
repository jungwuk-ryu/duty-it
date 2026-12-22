/// Where a volunteer program was posted.
enum VolunteerSource {
  duit('DUIT', '듀잇', '듀잇'),
  v1365('V1365', '1365 자원봉사포털', '1365'),
  vms('VMS', 'VMS 사회복지자원봉사', 'VMS');

  const VolunteerSource(this.serverValue, this.displayName, this.shortName);

  final String serverValue;
  final String displayName;

  /// The portal's name on a card. Hours done through 1365 or VMS are
  /// recorded there.
  final String shortName;

  /// Hours volunteered through it count on a public volunteering record.
  bool get recordsHours => this != duit;

  static VolunteerSource? tryParse(Object? value) {
    for (final source in values) {
      if (source.serverValue == value) return source;
    }
    return null;
  }
}
