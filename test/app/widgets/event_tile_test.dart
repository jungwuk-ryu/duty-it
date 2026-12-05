import 'package:duty_it/app/core/enums/event_type.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/widgets/event_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> mount(WidgetTester tester, Event event) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: SizedBox(
          width: 240,
          child: EventTile(event: event, onTap: () {}, onBookmarkTap: () {}),
        ),
      ),
    ),
  );

  // 공모전·서포터즈는 startAt·endAt 없이 모집 기간만 온다.
  Event contest({required DateTime recruitmentEndAt}) => Event(
    id: 1017,
    title: '공모전',
    eventType: EventType.CONTEST,
    recruitmentEndAt: recruitmentEndAt,
  );

  testWidgets('a contest is shown as ended once its deadline day has passed', (
    tester,
  ) async {
    await mount(
      tester,
      contest(
        recruitmentEndAt: DateTime.now().subtract(const Duration(days: 2)),
      ),
    );
    expect(find.text('종료된 행사'), findsOneWidget);
  });

  testWidgets('an open contest has no start-date D-day', (tester) async {
    await mount(
      tester,
      contest(recruitmentEndAt: DateTime.now().add(const Duration(days: 5))),
    );
    expect(find.text('종료된 행사'), findsNothing);
    expect(find.textContaining('D-'), findsNothing);
    expect(find.text('D-day'), findsNothing);
  });
}
