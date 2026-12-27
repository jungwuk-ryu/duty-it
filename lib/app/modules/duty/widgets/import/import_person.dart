import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_notes.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_import_controller.dart';
import 'package:duty_it/app/modules/duty/models/import_visit.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/question_page.dart';
import 'package:duty_it/app/widgets/radio_semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Asks whose duties to bring in, where several people have theirs in the
/// phone's calendar.
class ImportPerson extends StatelessWidget {
  const ImportPerson({super.key, required this.controller});

  final DutyImportController controller;

  @override
  Widget build(BuildContext context) => Obx(() {
    final chosen = controller.person.value;
    return QuestionPage(
      title: '내 근무 고르기',
      question: '어느 쪽이 내 근무예요?',
      note: '캘린더에 서로 다른 근무가 있어요. 고른 것만 옮겨요',
      sectionGap: 14,
      sections: [
        for (final (index, person) in controller.people.indexed)
          _Person(
            person: person,
            types: controller.roster.types,
            today: controller.today,
            isChosen: index == chosen,
            onTap: () {
              HapticFeedback.selectionClick();
              controller.person.value = index;
            },
          ),
      ],
      button: AppNormalButton(
        text: chosen == null ? '하나를 골라주세요' : '이 근무로 계속하기',
        enabled: chosen != null,
        onTap: controller.takePerson,
      ),
      onBack: controller.leaveStep,
    );
  });
}

/// The calendars somebody's duties are in, and a week of them to know them by.
class _Person extends StatelessWidget {
  const _Person({
    required this.person,
    required this.types,
    required this.today,
    required this.isChosen,
    required this.onTap,
  });

  final PhoneRoster person;
  final Map<String, DutyType> types;
  final DateTime today;
  final bool isChosen;
  final VoidCallback onTap;

  /// This week, or the nearest one with duties.
  List<DateTime> get _week {
    final notes = person.notes;
    final near = today.isBefore(notes.firstDay)
        ? notes.firstDay
        : today.isAfter(notes.lastDay)
        ? notes.lastDay
        : today;
    final sunday = DutyRoster.dayAfter(near, -(near.weekday % 7));
    return [for (var i = 0; i < 7; i++) DutyRoster.dayAfter(sunday, i)];
  }

  /// What [duty] is, or how it is written as long as nobody knows.
  DutyType _typeOf(NotedDuty duty) =>
      types[duty.meaning?.typeId] ??
      DutyType(
        id: '',
        letter: duty.title.characters.take(DutyType.maxLetterLength).string,
        name: duty.title,
        kind: DutyKind.unknown,
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = person.calendars.join(' · ');
    final week = _week;
    final days = [
      for (final day in week)
        switch (person.notes.duties[day]) {
          final duty? => _typeOf(duty),
          null => null,
        },
    ];
    final span = week.contains(today)
        ? '이번 주'
        : DutyWords.span(week.first, week.last, withMonth: true);
    return RadioSemantics(
      isChosen: isChosen,
      child: Semantics(
        button: true,
        label: [
          name,
          span,
          for (final (index, type) in days.indexed)
            if (type != null)
              '${AppUtils.weekDay2Text(week[index].weekday)} ${type.name}',
        ].join(', '),
        excludeSemantics: true,
        onTap: onTap,
        child: AnimatedContainer(
          duration: DuoMotion.durationOf(context) == Duration.zero
              ? Duration.zero
              : const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: isChosen ? colors.accentSurface : colors.subtleSurface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isChosen ? colors.accent : colors.subtleSurface,
              width: 1.5,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(22),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.3,
                            height: 1.4,
                          ),
                        ),
                        Text(
                          span,
                          style: TextStyle(
                            color: colors.secondaryText,
                            fontSize: 14,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final (index, type) in days.indexed)
                          Column(
                            spacing: 5,
                            children: [
                              Text(
                                AppUtils.weekDay2Text(week[index].weekday),
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(
                                  color: colors.muted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                              DutyTile(type, size: 36),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
