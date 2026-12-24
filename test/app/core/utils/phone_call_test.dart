import 'package:duty_it/app/core/utils/phone_call.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only a phone number is dialed', () {
    expect(PhoneCall.dialable('02-000-0000'), '020000000');
    expect(PhoneCall.dialable('+82 2-000-0000'), '+8220000000');
    expect(PhoneCall.dialable('문의: 담당자'), isNull);
    expect(PhoneCall.dialable('123'), isNull);
    expect(PhoneCall.dialable('02+1234567'), isNull);
  });

  test('the first of several numbers is dialed', () {
    expect(PhoneCall.dialable('02-200-0000~2'), '022000000');
    expect(PhoneCall.dialable('02-200-0000, 010-2000-0000'), '022000000');
    expect(PhoneCall.dialable('02–200–0000 / 02–300–0000'), '022000000');
    expect(PhoneCall.dialable('02-200-0000 (내선 12)'), '022000000');
    expect(PhoneCall.dialable('3층 031)200-0000'), '0312000000');
    expect(PhoneCall.lacksAreaCode('2000-0000~2'), isTrue);
  });

  test('a local number is known by its missing area code', () {
    expect(PhoneCall.lacksAreaCode('2000-0000'), isTrue);
    expect(PhoneCall.lacksAreaCode('200-0000'), isTrue);
    // Calling this would reach another line, 1372.
    expect(PhoneCall.lacksAreaCode('1372-0000'), isTrue);
    for (final whole in [
      '02-200-0000',
      '010-2000-0000',
      '070-2000-0000',
      '+82 2-200-0000',
      '1544-0000',
      '1666-0000',
      '1800-0000',
      '문의: 담당자',
    ]) {
      expect(PhoneCall.lacksAreaCode(whole), isFalse, reason: whole);
    }
  });
}
