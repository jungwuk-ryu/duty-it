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

  test('what follows a number is not dialed with it', () {
    for (final (written, dialed) in [
      ('02-200-0000 (123)', '022000000'),
      ('02-200-0000·0001', '022000000'),
      ('062-200-0000-1', '0622000000'),
      ('02-200-0000 (09:00~18:00)', '022000000'),
      ('010-2000-0000 9시~18시', '01020000000'),
      ('02-200-0000\n010-2000-0000', '022000000'),
      ('1588-0000 02-200-0000', '15880000'),
      ('09:00~18:00 02-200-0000', '022000000'),
    ]) {
      expect(PhoneCall.dialable(written), dialed, reason: written);
    }
    expect(PhoneCall.lacksAreaCode('2000-0000 (12)'), isTrue);
  });

  test('a number is dialed however its digits are parted', () {
    for (final (written, dialed) in [
      ('02·200·0000', '022000000'),
      ('031 8000 0000', '03180000000'),
      ('(02) 200 - 0000', '022000000'),
      ('0312000000', '0312000000'),
      ('0507-1300-0000', '050713000000'),
      ('+82 10 2000 0000', '+821020000000'),
      ('+1 212 555 0100', '+12125550100'),
    ]) {
      expect(PhoneCall.dialable(written), dialed, reason: written);
    }
  });

  test('digits typed in one row are parted as numbers are read', () {
    for (final (typed, read) in [
      ('01000000000', '010-0000-0000'),
      ('0212345678', '02-1234-5678'),
      ('021234567', '02-123-4567'),
      ('0311234567', '031-123-4567'),
      ('050712345678', '0507-1234-5678'),
      ('15880000', '1588-0000'),
      (' 010-0000-0000 ', '010-0000-0000'),
      ('+821000000000', '+821000000000'),
      ('소라 01000000000', '소라 01000000000'),
    ]) {
      expect(PhoneCall.grouped(typed), read, reason: typed);
    }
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
