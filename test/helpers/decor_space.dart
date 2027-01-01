import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/services/pictures/picture_files.dart';

import 'duty_rosters.dart';
import 'duty_space.dart';
import 'plus_line.dart';
import 'plus_shop.dart';

/// December 2026: three nights from the seventh, a long break from the
/// seventeenth.
const _december =
    'O D D E E O N N N O O D D E E E O O O D O N N O O E D D D O O';

/// A calendar of December 2026 with one of each thing on it, seen on the
/// eighth: an item on the tenth, a tape over the nights, a note on the
/// fourteenth, a title, and a day counted down to.
Future<DutySpaceFixture> openDecorated({
  DutyRole? role = DutyRole.nurse,
  bool isBare = false,
  PlusLine? plus,
  FakePlusShop? shop,
  PictureFiles? pictures,
}) async {
  final duty = await DutySpaceFixture.open(
    ids: role == DutyRole.nurse ? _december : '',
    plus: plus,
    shop: shop,
    pictures: pictures,
  );
  duty.store.saveSettings(DutySpaceSettings(role: role));
  if (isBare) return duty;
  duty.decorBook
    ..putItem(dutyDate('2026-12-10'), 'kong')
    ..putTape(
      dutyDate('2026-12-07'),
      const DecorTape(patternCode: 'stripe', days: 3, text: '나이트 3일'),
    )
    ..putTape(
      dutyDate('2026-12-14'),
      const DecorTape(patternCode: 'ink', days: 1, text: '치과'),
    )
    ..setTitle(DateTime(2026, 12), const MonthTitle('올해의 끝자락'))
    ..setDDay(DDay(date: dutyDate('2026-12-24'), name: '크리스마스 이브'));
  return duty;
}
