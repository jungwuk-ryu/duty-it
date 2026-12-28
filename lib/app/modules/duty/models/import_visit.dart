import 'dart:ui' as ui;

import 'package:duty_it/app/core/duty/capture/capture_reader.dart';
import 'package:duty_it/app/core/duty/duty_import.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';

/// A picture of a calendar while it is read and compared.
class ImportPicture {
  /// As it is shown. Null until it is open, and for good if it cannot be.
  ui.Image? image;

  /// What it says. Null until it is read, and for good if there is no calendar
  /// on it.
  CaptureReading? reading;

  void dispose() {
    image?.dispose();
    image = null;
  }
}

/// The duties in the phone that seem to be of one person, and what the
/// calendars they are in are called.
typedef PhoneRoster = ({List<String> calendars, DutyNotes notes});

/// What was read, before it is in the roster.
typedef ImportDraft = ({DutyImport import, List<ImportPicture> pictures});

/// What went into the roster.
typedef ImportResult = ({
  /// What the days had before, to put back.
  Map<DateTime, String?> before,

  /// How many days nobody could tell, which stayed empty.
  int left,

  /// The month to look at first.
  DateTime month,
});

/// One visit to the page that brings in duties, and what came of it.
class ImportVisit {
  ImportVisit({this.resumed, ImportSource? source})
    : source = source ?? resumed?.import.source ?? ImportSource.captures;

  /// What the last visit left behind.
  final ImportDraft? resumed;

  /// Where the duties are that it is for.
  final ImportSource source;

  /// Read, but not brought in.
  ImportDraft? left;
  ImportResult? result;
}
