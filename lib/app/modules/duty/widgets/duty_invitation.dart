import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/modules/decor/widgets/item_picture.dart';
import 'package:duty_it/app/modules/duty/widgets/calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/phone_calendar_line.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// A line on the calendar tab for those it could do more for: whoever never
/// said what they do may have duties to put in, and a student may have a
/// hospital by spring. Once answered or sent away it does not come back, for
/// students not before the next spring.
class DutyInvitation extends StatelessWidget {
  const DutyInvitation({super.key, this.below = 0});

  /// More room to what follows it, while it is there.
  final double below;

  /// From when the exam's results are out until most of them have begun.
  static bool _isSpring(DateTime day) => switch (day.month) {
    DateTime.february => day.day > 20,
    DateTime.march || DateTime.april => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<DutyStore>()) return const SizedBox.shrink();
    final store = Get.find<DutyStore>();
    final today = OwnDays.today();
    return Obx(() {
      final askedIn = store.askedStudentIn.value;
      Widget spaced(Widget line) => Padding(
        padding: EdgeInsets.only(bottom: below),
        child: line,
      );
      return AppAnimatedSize(
        child: switch (store.settings.value.role) {
          _ when CalendarGuide.isOn => const SizedBox(width: double.infinity),
          null when !store.hidesInvitation.value => spaced(
            CalendarLine(
              sign: const _Letters(),
              question: '병원에서 일하세요?',
              answer: '캘린더에 근무표 넣기',
              onTap: startRoster,
              closing: '다시 보지 않기',
              onClose: store.hideInvitation,
            ),
          ),
          DutyRole.student when _isSpring(today) && askedIn != today.year =>
            spaced(
              CalendarLine(
                sign: const ItemPicture(
                  DecorItem.stethoscope,
                  pose: ItemPose.day,
                  unit: 18,
                ),
                question: '병원에 합격했나요?',
                answer: '화면 바꾸기',
                onTap: () async {
                  await DutyRoleSheet.show(context);
                  // Whatever they said to it.
                  store.noteAskedStudent(today.year);
                },
                closing: '올해는 그만 보기',
                onClose: () => store.noteAskedStudent(today.year),
              ),
            ),
          // One thing at a time.
          _ => PhoneCalendarLine(below: below),
        },
      );
    });
  }
}

/// The duties of a ward, one over the other.
class _Letters extends StatelessWidget {
  const _Letters();

  static const _size = 28.0;
  static const _step = 20.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: _size + 2 * _step,
      height: _size,
      child: Stack(
        children: [
          for (final (index, id) in const ['D', 'E', 'N'].indexed)
            Positioned(
              left: index * _step,
              child: Container(
                foregroundDecoration: BoxDecoration(
                  border: Border.all(
                    color: context.colors.subtleSurface,
                    width: 1.5,
                    strokeAlign: BorderSide.strokeAlignOutside,
                  ),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: DutyTile(DutyType.builtInById[id], size: _size),
              ),
            ),
        ],
      ),
    ),
  );
}
