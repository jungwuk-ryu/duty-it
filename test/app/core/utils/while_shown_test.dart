import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('rests while the app is away', (tester) async {
    var count = 0;
    final looking = WhileShown(const Duration(seconds: 2), () async {
      count++;
    });
    await tester.pump(const Duration(seconds: 5));
    expect(count, 2);

    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    go([AppLifecycleState.inactive, AppLifecycleState.hidden]);
    await tester.pump(const Duration(seconds: 9));
    expect(count, 2);

    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump(const Duration(seconds: 2));
    expect(count, 3);

    looking.dispose();
    await tester.pump(const Duration(seconds: 9));
    expect(count, 3);
  });
}
