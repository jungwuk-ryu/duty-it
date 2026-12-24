import 'package:duty_it/app/modules/bookmark/controllers/bookmark_view_controller.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Bookmarks extends BookmarkViewController {
  @override
  // Nothing is loaded here.
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  tearDown(Get.reset);

  testWidgets('the jobs tab has its filter count what is bookmarked', (
    tester,
  ) async {
    JobFilterScope? scope;
    await tester.pumpWidget(
      GetMaterialApp(
        home: const SizedBox(),
        getPages: [
          GetPage(
            name: Routes.JOB_FILTER,
            page: () {
              scope = Get.arguments;
              return const SizedBox();
            },
          ),
        ],
      ),
    );
    final bookmarks = _Bookmarks()..selectedTab = BookmarkContentTab.job;
    addTearDown(bookmarks.onClose);

    bookmarks.openCurrentFilterPage();
    await tester.pumpAndSettle();
    expect((scope!.isBookmarks, scope!.searchKeyword), (true, null));
    // Bookmarks are not measured from anywhere.
    expect((scope!.distance, scope!.origin), (null, null));

    Get.back();
    await tester.pumpAndSettle();
    bookmarks
      ..searchQuery.value = '수술실'
      ..openCurrentFilterPage();
    await tester.pumpAndSettle();
    expect(scope!.searchKeyword, '수술실');
  });
}
