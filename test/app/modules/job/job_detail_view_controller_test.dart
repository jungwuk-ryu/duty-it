import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_url_launcher.dart';

class _Api extends ApiClient {
  RequestResult<JobPosting> answer = RequestFail(null);

  @override
  void onInit() {}

  @override
  Future<RequestResult<JobPosting>> getJobPostingDetail(int id) async => answer;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(Get.reset);

  test('shows the work address in a map app, without its postcode', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final phone = FakeUrlLauncher.install()..schemes = {'nmap', 'https'};
    final controller = JobDetailViewController()
      ..jobRx = const JobPosting(
        id: 1,
        location: '(41771) 대구광역시 서구 국채보상로 170',
      ).obs;

    await controller.openWorkLocationMap();

    final uri = Uri.parse(phone.launches.single.url);
    expect(uri.scheme, 'nmap');
    expect(uri.queryParameters['query'], '대구광역시 서구 국채보상로 170');
  });

  /// Asking again for a posting the server has taken down never helps.
  test('tells a posting taken down from one that did not load', () async {
    final api = _Api();
    Get.put<ApiClient>(api);
    final controller = JobDetailViewController()
      ..jobRx = const JobPosting(id: 1, title: '목록').obs;

    api.answer = RequestFail(const Response(statusCode: 404));
    await controller.loadJobDetail();
    expect(controller.isGone.value, isTrue);
    expect(controller.loadFailed.value, isFalse);
    expect(controller.job.title, '목록');

    api.answer = RequestFail(const Response(statusCode: 500));
    await controller.loadJobDetail();
    expect(controller.isGone.value, isFalse);
    expect(controller.loadFailed.value, isTrue);

    api.answer = RequestSuccess(const JobPosting(id: 1, title: '상세'));
    await controller.loadJobDetail();
    expect(controller.isGone.value, isFalse);
    expect(controller.loadFailed.value, isFalse);
    expect(controller.job.title, '상세');
  });
}
