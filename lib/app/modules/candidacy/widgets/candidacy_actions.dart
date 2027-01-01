import 'dart:async';

import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_sheet.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/alert_reach.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// What an application is put on the list and taken off it with. Each says what
/// comes of it, and has a way back for a while.
abstract final class CandidacyActions {
  static CandidacyBook get _book => Get.find<CandidacyBook>();

  /// Puts [posting] among the applications.
  static Future<void> add(JobPosting posting, {required bool hasApplied}) {
    final id = posting.id;
    final undo = _wayBack(id);
    _book.add(posting, hasApplied: hasApplied);
    if (hasApplied) return _tellApplied('지원 일정에 넣었어요', id, undo);
    _tell(
      _book.deadlineOf(id) == null
          ? '지원 일정에 넣었어요'
          : '지원 일정에 넣었어요. 마감 날이 캘린더에 보여요',
      undo,
    );
    return Future.value();
  }

  /// Marks one they got ready for as applied for.
  static Future<void> markApplied(int id) {
    final undo = _wayBack(id);
    _book.setApplied(id, true);
    return _tellApplied('${_book.nameOf(id)}에 지원했어요', id, undo);
  }

  static void remove(int id) {
    final name = _book.nameOf(id);
    final putBack = _book.remove(id);
    _tell('$name${KoreanParticle.object(name)} 지원 일정에서 뺐어요', putBack);
  }

  /// This phone read days in [postings] that were not there before.
  static void tellNews(List<int> postings) {
    if (postings.isEmpty) return;
    final id = postings.first;
    AppUtils.showSnackBar(
      postings.length == 1
          ? '${_book.nameOf(id)} 공고에서 새 날짜를 읽었어요'
          : '지원한 ${postings.length}곳의 공고에서 새 날짜를 읽었어요',
      duration: const Duration(seconds: 4),
      mainButton: SnackAction(
        label: '보기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          if (postings.length == 1) {
            open(id);
          } else {
            MainViewController.showTab(MainViewController.calendar);
          }
        },
      ),
    );
  }

  /// Its sheet, over the calendar that has its days.
  static void open(int id) {
    MainViewController.showTab(MainViewController.calendar);
    unawaited(CandidacySheet.show(Get.context!, id));
  }

  /// Leads back to how [id] is now.
  static VoidCallback _wayBack(int id) {
    final before = _book.candidacies.value[id];
    return () => before == null ? _book.remove(id) : _book.save(before);
  }

  /// Alarms are promised only where they can come.
  static Future<void> _tellApplied(
    String done,
    int id,
    VoidCallback undo,
  ) async {
    unawaited(HapticFeedback.mediumImpact());
    final schedule = _book.candidacies.value[id]?.schedule;
    final knowsDays =
        schedule != null &&
        SelectionStep.values.any((step) => schedule[step] != null);
    if (!_book.isLookedAfter) {
      _tell(
        knowsDays ? '$done. 발표와 면접 날이 캘린더에 보여요' : '$done. 발표 날을 알게 되면 적어 두세요',
        undo,
      );
      return;
    }
    final barrier = await AlertReach.barrier(
      requestPermission: Permission.notification.request,
      pushTurnedOff: AlertReach.appPushTurnedOff,
    );
    _tell(switch (barrier) {
      AlertBarrier.device => '$done. 알림은 기기 설정에서 허용하면 와요',
      AlertBarrier.app => '$done. 알림은 앱 설정에서 푸시를 켜면 와요',
      null when knowsDays => '$done. 발표와 면접 때 알려드릴게요',
      null => '$done. 발표와 면접 날이 나오면 알려드릴게요',
    }, undo);
  }

  static void _tell(String words, VoidCallback undo) => AppUtils.showSnackBar(
    words,
    duration: UndoWindow.time,
    mainButton: SnackAction(
      label: '되돌리기',
      onTap: () {
        if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
        undo();
      },
    ),
  );
}
