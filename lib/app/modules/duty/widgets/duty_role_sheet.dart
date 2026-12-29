import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

extension DutyRoleWords on DutyRole {
  String get label => switch (this) {
    DutyRole.nurse => '간호사',
    DutyRole.student => '간호학생 · 취업 준비',
    DutyRole.waiting => '발령 대기',
  };
}

/// Asks where somebody stands, which decides what the calendar tab holds.
class DutyRoleSheet extends StatelessWidget {
  const DutyRoleSheet({super.key});

  static Future<void> show(BuildContext context) =>
      ConditionSheet.show(context, (_) => const DutyRoleSheet());

  static const _choices = [
    (
      DutyRole.nurse,
      Icons.local_hospital_rounded,
      '병원에서 일해요',
      '캘린더에 근무표가 들어와요',
    ),
    (
      DutyRole.waiting,
      Icons.hourglass_top_rounded,
      '합격하고 발령을 기다려요',
      '지금 캘린더를 그대로 써요. 발령이 나면 바꿔 주세요',
    ),
    (
      DutyRole.student,
      Icons.school_rounded,
      '간호학생이거나 취업을 준비해요',
      '지금 캘린더를 그대로 써요',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final settings = store.settings.value;
      return ConditionSheet(
        title: '지금 어떤 상황이에요?',
        note: '언제든 바꿀 수 있고, 넣은 근무표는 그대로 남아요',
        children: [
          for (final (role, icon, title, note) in _choices)
            ConditionOption(
              icon: icon,
              title: title,
              note: note,
              isSelected: settings.role == role,
              onTap: () {
                Navigator.of(context).pop();
                chooseDutyRole(role);
              },
            ),
        ],
      );
    });
  }
}

/// Settles on [role] and goes where it has its calendar. The calendar tab
/// turns into the roster for a nurse, so one tap takes it back.
void chooseDutyRole(DutyRole role) {
  final store = Get.find<DutyStore>();
  final was = store.settings.value;
  if (was.role == role) return;
  store.saveSettings(
    DutySpaceSettings(role: role, opensFirst: role == DutyRole.nurse),
  );
  // From wherever it was asked, a nurse lands on the roster.
  if (role != DutyRole.nurse) return;
  MainViewController.showTab(MainViewController.calendar);
  AppUtils.showSnackBar(
    '캘린더에 근무표가 들어왔어요',
    mainButton: SnackAction(
      label: '되돌리기',
      onTap: () {
        if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
        store.saveSettings(was);
      },
    ),
  );
}
