import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

extension DutyRoleWords on DutyRole {
  String get label => switch (this) {
    DutyRole.nurse => '간호사',
    DutyRole.student => '간호학생',
    DutyRole.waiting => '발령 대기',
  };
}

/// Asks where somebody stands, which decides what the calendar tab holds.
class DutyRoleSheet extends StatelessWidget {
  const DutyRoleSheet({super.key, this.staysHere = false});

  /// Somebody who came for a roster lands on it as a nurse. Where they only
  /// say who they are, they [staysHere].
  static Future<void> show(BuildContext context, {bool staysHere = false}) =>
      ConditionSheet.show(context, (_) => DutyRoleSheet(staysHere: staysHere));

  final bool staysHere;

  static const _choices = [
    (DutyRole.student, Icons.school_outlined, '간호학생', '북마크한 행사의 모집 마감을 챙겨요'),
    (
      DutyRole.waiting,
      Icons.schedule_rounded,
      '합격했고 발령을 기다려요',
      '교육 신청 마감을 챙기고, 발령 나면 근무표 한 장으로 근무 공간을 열어요',
    ),
    (
      DutyRole.nurse,
      Icons.calendar_today_outlined,
      '병원에서 일해요',
      '근무표와 함께, 기록이 있는 근무 공간에서 시작해요',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final settings = store.settings.value;
      return ConditionSheet(
        title: '지금 어떤 상황이에요?',
        note: '고른 대로 캘린더와 시작 화면이 바뀌어요',
        children: [
          for (final (role, icon, title, note) in _choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RoleCard(
                icon: icon,
                title: title,
                note: note,
                isChosen: settings.role == role,
                onTap: () {
                  Navigator.of(context).pop();
                  _change(role);
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              AppUtils.keepWords(_promise),
              semanticsLabel: _promise,
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.5,
              ),
            ),
          ),
        ],
      );
    });
  }

  static const _promise = '바꿔도 북마크와 일정은 그대로 남아요.';

  void _change(DutyRole role) {
    if (!_settleOn(role)) return;
    if (role == DutyRole.nurse && !staysHere) {
      MainViewController.showTab(MainViewController.calendar);
    }
    AppUtils.showSnackBar('${role.label} 화면으로 바꿨어요');
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.note,
    required this.isChosen,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String note;
  final bool isChosen;
  final VoidCallback onTap;

  static const _corners = BorderRadius.all(Radius.circular(20));

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: RadioSemantics(
        isChosen: isChosen,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: _corners,
            side: BorderSide(
              color: isChosen ? colors.text : colors.border,
              width: 1.5,
            ),
          ),
          child: InkWell(
            borderRadius: _corners,
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    // Large text needs its place.
                    if (!stacksForText(context))
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.mutedSurface,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: SizedBox.square(
                          dimension: 42,
                          child: Icon(icon, size: 22, color: colors.text),
                        ),
                      ),
                    Expanded(child: _words(colors)),
                    _Mark(isOn: isChosen),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _words(AppPalette colors) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 2,
    children: [
      Text(
        AppUtils.keepWords(title),
        semanticsLabel: title,
        style: TextStyle(
          color: colors.text,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          letterSpacing: -.32,
          height: 1.4,
        ),
      ),
      Text(
        AppUtils.keepWords(note),
        semanticsLabel: note,
        style: TextStyle(
          color: colors.muted,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          height: 1.45,
        ),
      ),
    ],
  );
}

/// A ring, filled and checked where it [isOn].
class _Mark extends StatelessWidget {
  const _Mark({required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: isOn ? colors.text : null,
        shape: BoxShape.circle,
        border: Border.all(
          color: isOn ? colors.text : colors.text.withValues(alpha: .16),
          width: 2,
        ),
      ),
      child: SizedBox.square(
        dimension: 26,
        child: isOn
            ? Icon(Icons.check_rounded, size: 17, color: colors.surface)
            : null,
      ),
    );
  }
}

/// Whether [role] is another than before. As a nurse the app starts on the
/// roster.
bool _settleOn(DutyRole role) {
  final store = Get.find<DutyStore>();
  if (store.settings.value.role == role) return false;
  store.saveSettings(
    DutySpaceSettings(role: role, opensFirst: role == DutyRole.nurse),
  );
  return true;
}

/// Turns the calendar tab into the roster with one tap, which one more takes
/// back.
void startRoster() {
  final store = Get.find<DutyStore>();
  final was = store.settings.value;
  if (!_settleOn(DutyRole.nurse)) return;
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
