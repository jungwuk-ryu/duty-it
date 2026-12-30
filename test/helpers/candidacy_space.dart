import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'duty_rosters.dart';
import 'duty_space.dart';
import 'job_line.dart';

/// A posting of a made-up hospital, open until [until].
JobPosting postingOf(
  int id,
  String company, {
  String title = '2027년 신규 간호사 채용',
  String? until = '2027-01-05',
  SelectionSchedule? schedule,
  bool isActive = true,
  DateTime? checkedAt,
}) => JobPosting(
  id: id,
  companyName: company,
  title: title,
  receiptCloseDt: until?.replaceAll('-', '') ?? '',
  postingUrl: 'https://example.com/jobs/$id',
  selectionSchedule: schedule,
  isActive: isActive,
  checkedAt: checkedAt,
);

/// A phone on December 29th 2026, [uid] being signed in on it, that has
/// [applied] places on its list since the 20th and gets ready for others.
/// Notifications are let through unless [letsAlarmsIn] is off.
Future<DutySpaceFixture> openCandidacies(
  WidgetTester tester, {
  List<JobPosting> applied = const [],
  List<JobPosting> preparing = const [],
  String? uid = 'A',
  bool isOffered = true,
  bool letsAlarmsIn = true,
}) async {
  final granted = letsAlarmsIn ? 1 : 0;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('flutter.baseflow.com/permissions/methods'),
    (call) async => call.method == 'requestPermissions'
        ? {for (final permission in call.arguments as List) permission: granted}
        : granted,
  );
  final jobs = JobLine()
    ..uid = uid
    ..isOffered = isOffered
    ..listed = [...applied, ...preparing];
  for (final posting in [...applied, ...preparing]) {
    jobs.postings[posting.id] = posting;
  }
  final duty = await DutySpaceFixture.open(now: '2026-12-29 12:00', jobs: jobs);
  JobPostingX.clock = () => duty.now.seoulInstant;
  addTearDown(() => JobPostingX.clock = DateTime.now);
  Get.put<ApiClient>(jobs);
  for (final posting in applied) {
    duty.book.add(posting, hasApplied: true);
    duty.book.save(
      duty.book.candidacies.value[posting.id]!.copyWith(
        appliedOn: () => dutyDate('2026-12-20'),
      ),
    );
  }
  for (final posting in preparing) {
    duty.book.add(posting, hasApplied: false);
  }
  return duty;
}
