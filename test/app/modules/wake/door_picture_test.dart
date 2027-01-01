import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:duty_it/app/core/utils/qr_code.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/door_picture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/sharing_phone.dart';

void main() {
  Future<({ui.Image image, ByteData pixels})> read(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    return (image: image, pixels: (await image.toByteData())!);
  }

  testWidgets('is shared as a picture with the code by the door', (
    tester,
  ) async {
    final phone = SharingPhone(tester);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.runAsync(
      () => DoorPicture.share(tester.element(find.byType(SizedBox))),
    );
    final file = phone.files.single;
    expect(file.name, '듀잇 현관 QR.png');
    expect(file.type, 'image/png');

    final (:image, :pixels) = (await tester.runAsync(
      () => read(file.content),
    ))!;
    expect((image.width, image.height), (1080, 1350));
    bool isDark(double x, double y) =>
        pixels.getUint8((y.round() * image.width + x.round()) * 4) < 128;

    // Every square of the code is where a reader looks for it, with room
    // around them all. Only the marks in the corners are rounded.
    final code = QrCode.of(DoorPicture.text);
    final last = code.size - 7;
    bool isRounded(int x, int y) => [(0, 0), (last, 0), (0, last)].any(
      (mark) =>
          (x == mark.$1 || x == mark.$1 + 6) &&
          (y == mark.$2 || y == mark.$2 + 6),
    );
    final unit = (780 / (code.size + 8)).floorToDouble();
    final left = (1080 - code.size * unit) / 2;
    final top = 280 + (780 - code.size * unit) / 2;
    final wrong = [
      for (var y = -4; y < code.size + 4; y++)
        for (var x = -4; x < code.size + 4; x++)
          if (!isRounded(x, y) &&
              isDark(left + (x + .5) * unit, top + (y + .5) * unit) !=
                  (x >= 0 &&
                      y >= 0 &&
                      x < code.size &&
                      y < code.size &&
                      code.isDark(x, y)))
            (x, y),
    ];
    expect(wrong, isEmpty);
    image.dispose();
  });
}
