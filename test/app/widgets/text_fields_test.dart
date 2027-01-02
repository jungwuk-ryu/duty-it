import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // On iOS a cursor fades unless it is told not to, and has the phone draw the
  // whole screen 120 times a second for as long as the field is typed in.
  test('no field of the app has a cursor that fades', () {
    final field = RegExp(r'(?<!\w)(Cupertino)?Text(Form)?Field\(');
    final fading = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (file.readAsStringSync() case final code)
            for (final match in field.allMatches(code))
              if (!code
                  .substring(match.end)
                  .trimLeft()
                  .startsWith('cursorOpacityAnimates: false'))
                '${file.path} ${match.group(0)}',
    ];
    expect(fading, isEmpty);
  });
}
