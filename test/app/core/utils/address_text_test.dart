import 'package:duty_it/app/core/utils/address_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('leaves out what a form left in an address', () {
    for (final (registered, read) in const [
      ('(12345)  서울특별시 중구 듀잇로 33 (듀잇동)', '서울특별시 중구 듀잇로 33 (듀잇동)'),
      ('12345 서울특별시 중구 듀잇로 33', '서울특별시 중구 듀잇로 33'),
      ('서울특별시 중구 듀잇로 33, . (듀잇동)', '서울특별시 중구 듀잇로 33 (듀잇동)'),
      ('서울특별시 중구 듀잇로 33, (듀잇동, 듀잇병원)', '서울특별시 중구 듀잇로 33 (듀잇동, 듀잇병원)'),
      ('서울특별시 중구 듀잇2길 22 - (듀잇동)', '서울특별시 중구 듀잇2길 22 (듀잇동)'),
      ('서울특별시 중구 듀잇로 20-0,  (듀잇동)', '서울특별시 중구 듀잇로 20 (듀잇동)'),
      ('서울특별시 중구 듀잇로 25, , 202호', '서울특별시 중구 듀잇로 25, 202호'),
      ('서울특별시 중구 듀잇로 97, ,6~8층', '서울특별시 중구 듀잇로 97, 6~8층'),
      ('서울특별시 중구 듀잇로 100, .', '서울특별시 중구 듀잇로 100'),
      ('서울특별시 중구 듀잇로 1493 -', '서울특별시 중구 듀잇로 1493'),
      ('(12345)', ''),
      ('  ', ''),
    ]) {
      expect(AddressText.tidy(registered), read);
    }
  });

  test('keeps an address that has nothing to leave out', () {
    for (final address in const [
      '서울특별시 중구 듀잇로 158-10, 3,4,5층 (듀잇동)',
      '서울특별시 중구 듀잇로 22, (주)듀잇 2층',
      '서울특별시 중구 듀잇로 22, 603호(듀잇동, 듀잇빌딩)',
      '서울특별시 중구 3·15대로 850, 듀잇병원',
      '서울특별시 중구 듀잇동 산 10-3',
      '서울 중구',
    ]) {
      expect(AddressText.tidy(address), address);
    }
  });
}
