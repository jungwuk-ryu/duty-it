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

/// Asks whom the app is to be set up for, which decides what the calendar tab
/// holds.
class DutyRoleSheet extends StatelessWidget {
  const DutyRoleSheet({super.key, this.staysHere = false});

  /// Somebody who came for a roster lands on it as a nurse. Where they only
  /// say who they are, they [staysHere].
  static Future<void> show(BuildContext context, {bool staysHere = false}) =>
      ConditionSheet.show(context, (_) => DutyRoleSheet(staysHere: staysHere));

  final bool staysHere;

  /// What each of them has the app for, in one line.
  static const _choices = [
    (DutyRole.student, Icons.school_outlined, '행사, 봉사, 채용 일정을 모아 봐요'),
    (DutyRole.waiting, Icons.schedule_rounded, '합격하고 첫 출근을 기다려요'),
    (DutyRole.nurse, Icons.calendar_today_outlined, '근무표를 쓰고 친구와 맞춰 봐요'),
  ];

  @override
  Widget build(BuildContext context) {
    final store = Get.find<DutyStore>();
    return Obx(() {
      final settings = store.settings.value;
      return ConditionSheet(
        title: '어떤 화면으로 쓸까요?',
        children: [
          for (final (role, icon, note) in _choices)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _RoleCard(
                icon: icon,
                title: role.label,
                note: note,
                isChosen: settings.role == role,
                onTap: () {
                  Navigator.of(context).pop();
                  _change(role);
                },
              ),
            ),
        ],
      );
    });
  }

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
          color: colors.secondaryText,
          fontSize: 13,
          fontWeight: FontWeight.w500,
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
