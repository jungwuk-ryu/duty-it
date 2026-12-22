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
}
