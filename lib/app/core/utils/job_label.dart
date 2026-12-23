/// How a short answer about a posting is meant.
enum JobLabelTone {
  /// Good news for someone looking for a first job.
  open,

  /// Something to hurry for.
  urgent,
  plain,

  /// Only the employer can settle it.
  unsure,

  /// The posting does not say.
  missing,
}

/// An answer in the few words a list has room for.
typedef JobLabel = (String text, JobLabelTone tone);
