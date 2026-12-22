import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/modules/job/controllers/job_detail_view_controller.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/fake_url_launcher.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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
}
