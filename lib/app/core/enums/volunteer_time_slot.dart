/// The part of the day a volunteer program runs in.
enum VolunteerTimeSlot {
  morning('MORNING', '오전', endsAt: 12),
  afternoon('AFTERNOON', '오후', endsAt: 18),
  evening('EVENING', '저녁', endsAt: 24);

  const VolunteerTimeSlot(
    this.serverValue,
    this.displayName, {
    required this.endsAt,
  });

  final String serverValue;
  final String displayName;

  /// The hour it is over at.
  final int endsAt;

  static VolunteerTimeSlot? tryParse(Object? value) {
    for (final slot in values) {
      if (slot.serverValue == value) return slot;
    }
    return null;
  }
}
