import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/sample_roster.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/modules/decor/controllers/decor_controller.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/item_tray.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/scene_choices.dart';
import 'package:duty_it/app/modules/decor/widgets/tray/tray_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/start/controllers/calendar_guide.dart';
import 'package:duty_it/app/modules/start/widgets/sample_mark.dart';
import 'package:duty_it/app/modules/start/widgets/setup_picture.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:duty_it/app/widgets/tray_frame.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// The guide through a new calendar: a card at its foot with one thing to try
/// at a time. The calendar itself shows what comes of it.
class GuideTray extends StatelessWidget {
  const GuideTray(this.guide, {super.key});

  final CalendarGuide guide;

  @override
  Widget build(BuildContext context) {
    final decor = Get.find<DecorController>();
    final motion = DuoMotion.durationOf(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: '캘린더 둘러보기',
      child: TrayFrame(
        child: Obx(() {
          // It stays what it was while it goes away.
          final step = guide.step.value ?? guide.lastStep;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Head(guide, step: step),
              ConstrainedBox(
                constraints: BoxConstraints(
                  // On a low screen, or with very large text, some of the
                  // calendar has to stay in sight.
                  maxHeight: MediaQuery.sizeOf(context).height * .3,
                ),
                child: SingleChildScrollView(
                  child: AppAnimatedSize(
                    child: AnimatedSwitcher(
                      duration: motion,
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      layoutBuilder: (child, before) => Stack(
                        alignment: Alignment.topCenter,
                        children: [...before, ?child],
                      ),
                      // The next one comes in from where the last one went.
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(
                              child.key == ValueKey(step) ? .08 : -.08,
                              0,
                            ),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: ConstrainedBox(
                        key: ValueKey(step),
                        constraints: const BoxConstraints(minHeight: _least),
                        child: switch (step) {
                          GuideStep.paper => SceneChoices(
                            decor,
                            isNight: decor.decor.isNight(
                              isDark:
                                  Theme.of(context).brightness ==
                                  Brightness.dark,
                            ),
                          ),
                          GuideStep.items => Center(
                            heightFactor: 1,
                            child: OfferedItems(decor),
                          ),
                          GuideStep.duties => _Gains(today: decor.today),
                        },
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          );
        }),
      ),
    );
  }

  /// As high as the papers are, so that the calendar stays where it is from
  /// one step to the next.
  static const _least = 82.0;
}

/// What there is to try, how much of it, and the ways on and out.
class _Head extends StatelessWidget {
  const _Head(this.guide, {required this.step});

  final CalendarGuide guide;
  final GuideStep step;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final steps = guide.steps;
    final isLast = step == steps.last;
    final text = Text(
      switch (step) {
        GuideStep.paper => '배경을 골라 보세요',
        GuideStep.items => '소품도 놓아 보세요',
        GuideStep.duties => '근무를 채우면',
      },
      style: TextStyle(
        color: colors.text,
        fontSize: 16,
        fontWeight: FontWeight.w800,
        letterSpacing: -.3,
        height: 1.35,
      ),
    );
    final title = Semantics(
      header: true,
      liveRegion: true,
      child: step == GuideStep.duties
          ? Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Flexible(child: text),
                const SampleMark(),
              ],
            )
          : text,
    );
    final what = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        title,
        _Way(steps, step: step),
      ],
    );
    final ways = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        TextButton(
          onPressed: guide.end,
          style: TextButton.styleFrom(
            foregroundColor: colors.secondaryText,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            textStyle: Theme.of(context).textTheme.labelLarge
                ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          child: Text(step == GuideStep.duties ? '나중에' : '건너뛰기'),
        ),
        TrayDoneButton(
          label: step == GuideStep.duties
              ? '내 근무 넣기'
              : isLast
              ? '완료'
              : '다음',
          onTap: step == GuideStep.duties
              ? guide.bringIn
              : () => guide.next(
                  moves: DuoMotion.durationOf(context) > Duration.zero,
                ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 10),
      child: stacksForText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                what,
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FittedBox(fit: BoxFit.scaleDown, child: ways),
                ),
              ],
            )
          : Row(
              children: [
                Expanded(child: what),
                ways,
              ],
            ),
    );
  }
}

/// How far along it is.
class _Way extends StatelessWidget {
  const _Way(this.steps, {required this.step});

  final List<GuideStep> steps;
  final GuideStep step;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      label: '${steps.length}단계 중 ${steps.indexOf(step) + 1}단계',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          for (final each in steps)
            AnimatedContainer(
              duration: DuoMotion.durationOf(context),
              curve: Curves.easeOutCubic,
              width: each == step ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: each == step ? colors.accent : colors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );
  }
}

/// What comes with a roster, besides the calendar above, on this phone.
class _Gains extends StatelessWidget {
  const _Gains({required this.today});

  final DateTime today;

  static bool get _hasAlarms => switch (WakeKeeper.current?.standing) {
    null || WakeStanding.timesOnly => false,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final sample = SampleRoster.around(today);
    final gains = [
      if (_hasAlarms) (SetupStep.alarm, '근무별 알람'),
      if (HomeWidgetService.current?.isAvailable ?? false)
        (SetupStep.widget, '홈 화면 위젯'),
      if (FriendService.current?.isOffered.value ?? false)
        (SetupStep.friends, '같이 쉬는 날'),
      (SetupStep.records, '한 달 기록'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: trayMargin),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (step, label) in gains)
            Expanded(
              child: Column(
                spacing: 6,
                children: [
                  SetupPicture(
                    step,
                    next: sample.typeOn(DutyRoster.dayAfter(today)),
                    month: DutyMonthSummary.of(
                      sample,
                      DateTime.utc(today.year, today.month - 1),
                    ),
                    // As early as a day shift wants it.
                    wakesAt: today.add(const Duration(hours: 5, minutes: 20)),
                  ),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
