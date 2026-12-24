import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/sort_direction.dart';
import 'package:duty_it/app/core/models/host.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/search_filter/widgets/host_selection_bottom_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Api extends ApiClient {
  final requests = <Completer<RequestResult<List<Host>>>>[];

  @override
  void onInit() {}

  @override
  Future<RequestResult<List<Host>>> getHosts({
    int page = 0,
    int size = 10,
    SortDirection? sortDirection,
    String? field,
  }) {
    final request = Completer<RequestResult<List<Host>>>();
    requests.add(request);
    return request.future;
  }
}

void main() {
  late _Api api;

  setUp(() => api = Get.put<ApiClient>(_Api()) as _Api);
  tearDown(Get.reset);

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(body: HostSelectionBottomModal(onHostSelected: (_) {})),
      ),
    );
    await tester.pump();
  }

  final nothingFound = find.text('검색 결과가 존재하지 않습니다.');
  const hosts = [Host(id: 1, name: '대한간호협회'), Host(id: 2, name: '한빛병원')];

  testWidgets('hosts on their way are not said to be missing', (tester) async {
    await open(tester);
    expect(nothingFound, findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    api.requests.single.complete(RequestSuccess(hosts));
    await tester.pumpAndSettle();
    expect(find.text('대한간호협회'), findsOneWidget);
    expect(find.text('한빛병원'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '없는 기관');
    await tester.pump(const Duration(milliseconds: 300));
    expect(nothingFound, findsOneWidget);
  });

  testWidgets('hosts that did not load can be loaded again', (tester) async {
    await open(tester);
    api.requests.single.complete(RequestFail(null));
    await tester.pumpAndSettle();
    expect(nothingFound, findsNothing);
    expect(find.text(AppUtils.keepWords('주최 목록을 불러오지 못했어요')), findsOneWidget);

    await tester.tap(find.text('다시 시도'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    api.requests.last.complete(RequestSuccess(hosts));
    await tester.pumpAndSettle();
    expect(find.text('대한간호협회'), findsOneWidget);
  });
}
