import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_month_summary.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_setup.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/wake/wake_phone_state.dart';
import 'package:duty_it/app/modules/calendar/controllers/calendar_view_controller.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/phone_calendar_line.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/modules/start/widgets/setup_picture.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/wake_sheet.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/home_widget/home_widget_platform.dart';
import 'package:duty_it/app/services/home_widget/home_widget_service.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// What is worth setting up once a roster is in, one thing at a time. It goes
/// for good with the last of them, or when it is closed.
class SetupCard extends StatefulWidget {
  const SetupCard({super.key, required this.now});

  /// Korea's wall clock.
  final DateTime now;

  @override
  State<SetupCard> createState() => _SetupCardState();
}

class _SetupCardState extends State<SetupCard> {
  final _store = Get.find<DutyStore>();
  final _space = Get.find<DutySpaceController>();

  /// What was on the card last.
  SetupStep? _shown;

  /// The last month gone by that is in to its last day.
  DutyMonthSummary? _monthGoneBy() {
    final roster = _store.roster.value;
    final first = roster.firstDay;
    if (first == null) return null;
    final now = widget.now;
    for (var back = 1; back <= 12; back++) {
      final month = DateTime.utc(now.year, now.month - back);
      if (month.isBefore(DateTime.utc(first.year, first.month))) return null;
      final summary = DutyMonthSummary.of(roster, month);
      if (summary.knownDays == summary.days) return summary;
    }
    return null;
  }

  /// What there is to set up on this phone, and whether it is.
  Map<SetupStep, bool> _steps({required bool canLookBack}) {
    final done = _store.setup.value.done;
    return {
      for (final step in SetupStep.values)
        step: ?done.contains(step) ? true : _isOn(step, canLookBack),
    };
  }

  bool? _isOn(SetupStep step, bool canLookBack) => switch (step) {
    SetupStep.records => canLookBack ? false : null,
    SetupStep.alarm => switch (WakeKeeper.current?.standing) {
      null || WakeStanding.timesOnly => null,
      WakeStanding.off =>
        _store.roster.value.shiftAfter(widget.now) == null ? null : false,
      // What keeps it from ringing is told where the alarm is.
      WakeStanding.on || WakeStanding.refused => true,
    },
    SetupStep.widget => switch (HomeWidgetService.current) {
      final service? when service.isAvailable => service.isInstalled(
        HomeWidgetKind.duty,
      ),
      _ => null,
    },
    SetupStep.appointments =>
      // The line above the month offers it already.
      _space.deviceCalendar.isKnown && !PhoneCalendarLine.isDue
          ? _space.deviceCalendar.isOn
          : null,
    SetupStep.friends => switch (FriendService.current) {
      final service? when service.isOffered.value =>
        service.book.value.friends.isNotEmpty,
      _ => null,
    },
  };

  static SetupStep? _next(Map<SetupStep, bool> steps, DutySetup setup) => [
    for (final MapEntry(key: step, value: isDone) in steps.entries)
      if (!isDone && !setup.putOff.contains(step)) step,
  ].firstOrNull;

  /// Keeps what was done meanwhile, wherever in the app that was. The card is
  /// over once what it showed last is seen to and nothing else is left.
  void _keep(Map<SetupStep, bool> steps, SetupStep? step) {
    if (!mounted) return;
    final last = _shown;
    _shown = step;
    final was = _store.setup.value;
    final setup = was.withDone([
      for (final MapEntry(key: step, value: isDone) in steps.entries)
        if (isDone) step,
    ]);
    if (step == null &&
        last != null &&
        (setup.done.contains(last) || setup.putOff.contains(last))) {
      _store.saveSetup(setup.over);
    } else if (setup.done.length > was.done.length) {
      _store.saveSetup(setup);
    }
  }

  Future<void> _go(SetupStep step, DutyMonthSummary? month) async {
    switch (step) {
      case SetupStep.records:
        _store.saveSetup(_store.setup.value.withDone([step]));
        Get.find<CalendarViewController>().showMonth(month!.month);
        _space.isYearly.value = false;
        MainViewController.showTab(MainViewController.dutyRecords);
      case SetupStep.alarm:
        unawaited(WakeSheet.show(context, turnsOn: true));
      case SetupStep.widget:
        unawaited(Get.toNamed<void>(Routes.HOME_WIDGETS));
      case SetupStep.appointments:
        await _space.deviceCalendar.toggle();
        if (_space.deviceCalendar.isOn) {
          AppUtils.showSnackBar('폰 캘린더를 이었어요. 약속이 근무 옆에 나와요');
        }
      case SetupStep.friends:
        // What an account is good for there is told on their page.
        if (FriendService.current?.isSignedIn.value ?? false) {
          unawaited(AddFriendSheet.show(context));
        } else {
          MainViewController.showTab(MainViewController.dutyFriends);
        }
    }
  }

  void _putOff(SetupStep step, Map<SetupStep, bool> steps) {
    if (step == SetupStep.alarm) WakeKeeper.current?.waveAway();
    final setup = _store.setup.value.without(step);
    _store.saveSetup(setup);
    if (_next(steps, setup) == null) {
      AppUtils.showSnackBar(_whereLater(steps));
    }
  }

  void _close(Map<SetupStep, bool> steps) {
    final was = _store.setup.value;
    final keeper = WakeKeeper.current;
    final offersAlarm = steps[SetupStep.alarm] == false;
    final wasSettled = keeper?.isSettled.value ?? true;
    if (offersAlarm) keeper?.waveAway();
    _store.saveSetup(was.over);
    AppUtils.showSnackBar(
      _whereLater(steps),
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          if (offersAlarm && !wasSettled) keeper?.waveAway(false);
          _store.saveSetup(was);
        },
      ),
    );
  }

  /// Where to find what was left undone.
  static String _whereLater(Map<SetupStep, bool> steps) {
    bool isLeft(SetupStep step) => steps[step] == false;
    return isLeft(SetupStep.alarm) ||
            isLeft(SetupStep.widget) ||
            isLeft(SetupStep.appointments)
        ? '앱 설정에서 언제든 할 수 있어요'
        : isLeft(SetupStep.friends)
        ? '‘함께’ 탭에서 언제든 부를 수 있어요'
        : '‘기록’ 탭에서 언제든 볼 수 있어요';
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final month = _monthGoneBy();
    final steps = _steps(canLookBack: month != null);
    final setup = _store.setup.value;
    final step = _next(steps, setup);
    WidgetsBinding.instance.addPostFrameCallback((_) => _keep(steps, step));
    if (step == null) return const SizedBox.shrink();

    final roster = _store.roster.value;
    final (title, note, action) = switch (step) {
      SetupStep.records => (
        '${month!.month.month}월 돌아보기',
        _countWords(month),
        '보기',
      ),
      SetupStep.alarm => ('출근 알람 맞추기', '근무마다 일어날 시각이 달라요', '맞추기'),
      SetupStep.widget => (
        defaultTargetPlatform == TargetPlatform.iOS
            ? '홈·잠금 화면에 놓기'
            : '홈 화면에 놓기',
        '앱을 열지 않아도 다음 근무가 보여요',
        '고르기',
      ),
      SetupStep.appointments => ('약속도 같이 보기', '폰 캘린더를 이으면 근무 옆에 나와요', '잇기'),
      SetupStep.friends => ('친구 부르기', '같이 쉬는 날이 저절로 보여요', '부르기'),
    };
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    return DutyCardFrame(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Head(
            steps: steps,
            step: step,
            putOff: setup.putOff,
            motion: motion,
            onClose: () => _close(steps),
          ),
          const SizedBox(height: 6),
          AppAnimatedSize(
            child: AnimatedSwitcher(
              duration: motion,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder: (child, before) => Stack(
                alignment: Alignment.topLeft,
                children: [...before, ?child],
              ),
              // The next one comes in from where the last one went.
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween(
                    begin: Offset(child.key == ValueKey(step) ? .08 : -.08, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: _Step(
                key: ValueKey(step),
                picture: SetupPicture(
                  step,
                  next: _nextDuty(roster),
                  month: month,
                  wakesAt: _wakesAt(),
                ),
                title: title,
                note: note,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TwoButtons(
            quiet: '나중에',
            onQuiet: () => _putOff(step, steps),
            main: action,
            onMain: () => unawaited(_go(step, month)),
          ),
        ],
      ),
    );
  });

  /// An early morning, if there is one ahead.
  DateTime? _wakesAt() {
    final plan = WakeKeeper.current?.plan.value;
    return (plan?.nextMorning(widget.now) ?? plan?.after(widget.now))?.ringsAt;
  }

  DutyType? _nextDuty(DutyRoster roster) =>
      roster.shiftAfter(widget.now)?.type ??
      roster.typeOn(AppUtils.calendarDay(widget.now));

  static String _countWords(DutyMonthSummary month) {
    final nights = month.countOfKind(DutyKind.night);
    return '${nights == 0 ? '' : '나이트 $nights번, '}'
        '쉰 날 ${month.restDays}일을 벌써 세어 뒀어요';
  }
}

/// What the card is, how far it has come and the way to be rid of it.
class _Head extends StatelessWidget {
  const _Head({
    required this.steps,
    required this.step,
    required this.putOff,
    required this.motion,
    required this.onClose,
  });

  final Map<SetupStep, bool> steps;
  final SetupStep step;
  final Set<SetupStep> putOff;
  final Duration motion;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final done = DutyColors.of(context).ok;
    Widget dot(Color color, {bool isHere = false}) => AnimatedContainer(
      duration: motion,
      curve: Curves.easeOutCubic,
      width: isHere ? 18 : 7,
      height: 7,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3.5),
      ),
    );
    // The roster was the first thing to do, and is.
    final doneCount = 1 + steps.values.where((isDone) => isDone).length;
    return Row(
      children: [
        Expanded(
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  '시작 준비',
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    height: 1.4,
                  ),
                ),
              ),
              Semantics(
                label: '${steps.length + 1}개 가운데 $doneCount개 했어요',
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    dot(done),
                    for (final MapEntry(key: step, value: isDone)
                        in steps.entries)
                      dot(
                        isDone
                            ? done
                            : step == this.step
                            ? colors.text
                            : putOff.contains(step)
                            ? colors.border
                            : colors.disabled,
                        isHere: step == this.step,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: onClose,
          style: TextButton.styleFrom(
            foregroundColor: colors.secondaryText,
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            textStyle: const TextStyle(
              // A button's own style replaces the theme's font.
              fontFamily: FontFamily.pretendard,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: const Text('닫기', semanticsLabel: '시작 준비 닫기'),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    super.key,
    required this.picture,
    required this.title,
    required this.note,
  });

  final Widget picture;
  final String title;
  final String note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final words = Semantics(
      container: true,
      // It takes the place of the one before without a move.
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            AppUtils.keepWords(title),
            semanticsLabel: title,
            style: TextStyle(
              color: colors.text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.4,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            style: TextStyle(
              color: colors.secondaryText,
              fontSize: 14,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
    return stacksForText(context)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Align(alignment: Alignment.centerLeft, child: picture),
              words,
            ],
          )
        : Row(
            spacing: 14,
            children: [
              picture,
              Expanded(child: words),
            ],
          );
  }
}
