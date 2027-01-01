import 'package:flutter/foundation.dart';

/// Whom the duty space is for.
enum DutyRole {
  nurse('NURSE'),
  student('STUDENT'),

  /// Hired, and waiting for the first day.
  waiting('WAITING');

  const DutyRole(this.code);

  /// How the server writes it.
  final String code;
}

/// What the duty space opens as. Chosen on one phone, the others do not ask.
@immutable
class DutySpaceSettings {
  const DutySpaceSettings({this.role, this.opensFirst = false});

  factory DutySpaceSettings.fromValue(Map<String, dynamic> value) =>
      DutySpaceSettings(
        role: DutyRole.values
            .where((role) => role.code == value['role'])
            .firstOrNull,
        opensFirst: value['opensFirst'] == true,
      );

  /// Null until the person says.
  final DutyRole? role;

  /// The app starts on the roster.
  final bool opensFirst;

  Map<String, dynamic> toValue() => {
    'role': role?.code,
    'opensFirst': opensFirst,
  };

  @override
  bool operator ==(Object other) =>
      other is DutySpaceSettings &&
      other.role == role &&
      other.opensFirst == opensFirst;

  @override
  int get hashCode => Object.hash(role, opensFirst);
}
