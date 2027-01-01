import 'package:duty_it/app/core/duty/duty_import.dart';

/// What the steps of the import call the place duties are from.
extension ImportWords on ImportSource {
  String get origin => switch (this) {
    ImportSource.captures => '캡처',
    ImportSource.photo => '사진',
    ImportSource.phone => '캘린더',
  };

  /// What stands for a duty there.
  String get sign => this == ImportSource.phone ? '제목' : '표시';
}
