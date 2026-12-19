/// The part of the day a volunteer program runs in.
enum VolunteerTimeSlot {
  morning('MORNING', '오전'),
  afternoon('AFTERNOON', '오후'),
  evening('EVENING', '저녁');

  const VolunteerTimeSlot(this.serverValue, this.displayName);

  final String serverValue;
  final String displayName;

  static VolunteerTimeSlot? tryParse(Object? value) {
    for (final slot in values) {
      if (slot.serverValue == value) return slot;
    }
    return null;
  }
}
