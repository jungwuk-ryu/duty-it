import 'package:duty_it/app/widgets/phone_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('offers a call only to a number that a phone can reach', (
    tester,
  ) async {
    var calls = 0;
    Future<void> show(String phone) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhoneRow(label: '문의 전화', phone: phone, onCall: () => calls++),
        ),
      ),
    );

    await show('02-200-0000');
    expect(find.text('문의 전화'), findsOneWidget);
    await tester.tap(find.text('전화하기'));
    expect(calls, 1);

    await show('2000-0000');
    expect(find.text('2000-0000'), findsOneWidget);
    expect(find.text('문의 전화 · 지역번호 미등록'), findsOneWidget);
    expect(find.text('전화하기'), findsNothing);
  });
}
