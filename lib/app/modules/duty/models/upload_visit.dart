import 'dart:ui' as ui;

import 'package:duty_it/app/core/friends/ward_draft.dart';

/// A roster that was read from a photo and is not the ward's yet, with the
/// rows of that photo laid flat.
typedef UploadDraft = ({WardDraft roster, ui.Image picture});

/// One visit to the page that puts a roster in for the whole ward, and what
/// came of it.
class UploadVisit {
  UploadVisit(DateTime month, {this.resumed})
    : month = DateTime.utc(month.year, month.month);

  /// The month it is meant for.
  final DateTime month;

  /// What the last visit left behind.
  final UploadDraft? resumed;

  /// Read, but not put in.
  UploadDraft? left;

  /// The month that was put in.
  DateTime? uploaded;
}
