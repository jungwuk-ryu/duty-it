// ignore_for_file: depend_on_referenced_packages

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/models/event_detail.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/modules/bookmark/bookmark_verification.dart';
import 'package:duty_it/app/modules/event/views/event_detail_view.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/event_deep_link_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Auth extends AuthService {
  @override
  // The fixture needs a guest without production storage or providers.
  // ignore: must_call_super
  void onInit() {}
  @override
  bool isLoggined() => false;
}

class _Api extends ApiClient {
  RequestResult<EventDetail> answer = RequestFail(null);
  int loads = 0;

  @override
  void onInit() {}
  @override
  Future<void> increaseViewCount(int eventId) async {}
  @override
  Future<RequestResult<EventDetail>> getEventDetail(int eventId) async {
    loads++;
    return answer;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/firebase_analytics'),
          (_) async => null,
        );
  });
  setUp(() {
    Get.reset();
    Get.testMode = true;
    Get.put<AuthService>(_Auth());
    api = _Api();
    Get.put<ApiClient>(api);
  });
  tearDown(Get.reset);

  /// What the page's banner offers: the summary below it has a retry too.
  Finder offer(String label) => find.descendant(
    of: find.byType(MaterialBanner),
    matching: find.text(label),
  );

  Future<void> open(
    WidgetTester tester, {
    Event event = const Event(id: 7, title: '목록에서 본 행사'),
  }) async {
    await tester.pumpWidget(
      GetMaterialApp(
        home: EventDetailView(eventRx: event.obs, onBookmarkTap: () async {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('an event that did not load can be asked for again', (
    tester,
  ) async {
    api.answer = RequestFail(const Response(statusCode: 500));
    await open(tester);
    expect(find.text('최신 행사 정보를 불러오지 못했어요.'), findsOneWidget);
    expect(find.text('목록에서 본 행사'), findsOneWidget);

    api.answer = RequestSuccess(
      const EventDetail(
        event: Event(id: 7, title: '지금의 행사'),
        status: 'RECRUITING',
        viewCount: 0,
      ),
    );
    await tester.tap(offer('다시 시도'));
    await tester.pumpAndSettle();

    expect(api.loads, 2);
    expect(find.text('최신 행사 정보를 불러오지 못했어요.'), findsNothing);
    expect(find.text('지금의 행사'), findsOneWidget);
  });

  testWidgets('public detail preserves the last known bookmark', (
    tester,
  ) async {
    api.answer = RequestSuccess(
      const EventDetail(
        event: Event(id: 7, title: '지금의 행사'),
        status: 'RECRUITING',
        viewCount: 0,
      ),
      guestFallback: true,
    );
    await open(tester, event: const Event(id: 7, isBookmarked: true));
    final event = tester
        .widget<EventDetailView>(find.byType(EventDetailView))
        .eventRx;
    expect(event.value.title, '지금의 행사');
    expect(event.value.isBookmarked, isTrue);
    expect(event.needsBookmarkRefresh, isTrue);
  });

  testWidgets('a public link still opens while bookmark login is down', (
    tester,
  ) async {
    api.answer = RequestSuccess(
      const EventDetail(
        event: Event(id: 8, title: '링크로 연 행사'),
        status: 'RECRUITING',
        viewCount: 0,
      ),
      guestFallback: true,
    );
    await tester.pumpWidget(GetMaterialApp(home: const SizedBox()));
    final service = EventDeepLinkService()..markNavigationReady();
    await service.openEvent(8);
    await tester.pumpAndSettle();
    final event = tester
        .widget<EventDetailView>(find.byType(EventDetailView))
        .eventRx;
    expect(api.loads, 1);
    expect(event.value.id, 8);
    expect(event.needsBookmarkRefresh, isTrue);
  });

  /// Asking again for an event the server has taken down never helps.
  testWidgets('an event taken down offers the way back, not a retry', (
    tester,
  ) async {
    api.answer = RequestFail(const Response(statusCode: 404));
    await open(tester);

    expect(find.text('더 이상 볼 수 없는 행사예요.'), findsOneWidget);
    expect(offer('돌아가기'), findsOneWidget);
    expect(offer('다시 시도'), findsNothing);
    expect(find.text('목록에서 본 행사'), findsOneWidget);
  });

  testWidgets('the page tells who holds the event', (tester) async {
    await open(
      tester,
      event: const Event(
        id: 7,
        title: '목록에서 본 행사',
        host: Host(id: 3, name: '대한간호협회'),
      ),
    );

    expect(find.text('주최 안내', skipOffstage: false), findsOneWidget);
    // Under the title, and on the organizer's own card.
    expect(find.text('대한간호협회', skipOffstage: false), findsNWidgets(2));
  });

  testWidgets(
    'an event the server names no organizer for says nothing of one',
    (tester) async {
      await open(tester);

      expect(find.text('?', skipOffstage: false), findsNothing);
      expect(find.text('주최 안내', skipOffstage: false), findsNothing);
    },
  );
}
