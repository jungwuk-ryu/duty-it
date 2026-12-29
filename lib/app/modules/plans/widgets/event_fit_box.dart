import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/models/event.dart';
import 'package:duty_it/app/core/plans/event_fit.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_day_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/plans/own_days.dart';
import 'package:duty_it/app/modules/plans/widgets/event_fit_line.dart';
import 'package:duty_it/app/services/calendar_service.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Whether one has time for an event, on its page: in words, and in the duties
/// of the days around it. Takes no room where there is nothing to say.
class EventFitBox extends StatefulWidget {
  const EventFitBox(this.event, {super.key, this.margin = EdgeInsets.zero});

  final Event event;
  final EdgeInsets margin;

  @override
  State<EventFitBox> createState() => _EventFitBoxState();
}

class _EventFitBoxState extends State<EventFitBox> {
  /// What else is on then, null until it has been looked up.
  OthersOn? _others;
  int _looks = 0;
  StreamSubscription<int>? _calendarChanges;

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<CalendarService>()) {
      _calendarChanges = Get.find<CalendarService>().revision.listen(
        (_) => unawaited(_look()),
      );
    }
    unawaited(_look());
  }

  @override
  void didUpdateWidget(EventFitBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    final event = widget.event;
    if (event.title != oldWidget.event.title ||
        event.startAt != oldWidget.event.startAt ||
        event.endAt != oldWidget.event.endAt) {
      unawaited(_look());
    }
  }

  @override
  void dispose() {
    unawaited(_calendarChanges?.cancel());
    super.dispose();
  }

  Future<void> _look() async {
    final look = ++_looks;
    final plan = EventFit.planOf(widget.event);
    if (plan == null || DutyStore.current == null) return;
    final others = await OwnDays.besides(widget.event, plan);
    if (mounted && look == _looks) setState(() => _others = others);
  }

  @override
  Widget build(BuildContext context) => AppAnimatedSize(
    child: DutyStore.current == null
        ? const SizedBox(width: double.infinity)
        : Obx(() {
            final store = Get.find<DutyStore>();
            final hasDuties = store.isNurse && store.hasDuties;
            final fit = OwnDays.fullFitOf(widget.event, _others);
            if (fit == null) return const SizedBox(width: double.infinity);
            return Padding(
              padding: widget.margin,
              child: _Verdict(fit, store: hasDuties ? store : null),
            );
          }),
  );
}

class _Verdict extends StatelessWidget {
  const _Verdict(this.fit, {required this.store});

  final EventFit fit;

  /// Null for somebody without duties.
  final DutyStore? store;

  /// More than these nobody reads there.
  static const _mostNotes = 3;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final look = fit.kind.lookIn(context);
    final store = this.store;
    final wish = store == null ? null : _Wish.of(fit, store);
    final notes = [...fit.notes, ?wish?.note].take(_mostNotes);
    return Material(
      color: colors.subtleSurface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: store == null
                ? null
                : () => unawaited(DutyDaySheet.show(context, fit.plan.day)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: look.surface,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(look.icon, size: 20, color: look.ink),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppUtils.keepWords(fit.title),
                              semanticsLabel: fit.title,
                              style: TextStyle(
                                color: colors.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.3,
                                height: 1.4,
                              ),
                            ),
                            for (final note in notes)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  AppUtils.keepWords(note),
                                  semanticsLabel: note,
                                  style: TextStyle(
                                    color: colors.secondaryText,
                                    fontSize: 13.5,
                                    height: 1.45,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (store != null)
                        ExcludeSemantics(
                          child: Icon(
                            Icons.chevron_right_rounded,
                            size: 22,
                            color: colors.muted,
                          ),
                        ),
                    ],
                  ),
                  if (store != null) _Days(fit, roster: store.roster.value),
                ],
              ),
            ),
          ),
          if (wish?.action case (:final icon, :final label, :final onTap))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Align(
                alignment: Alignment.centerLeft,
                child: DutyCardButton(
                  icon: icon,
                  label: label,
                  onTap: () => onTap(context),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// What one can do about a day nobody knows the duty of yet.
class _Wish {
  const _Wish({this.note, this.action});

  final String? note;
  final ({IconData icon, String label, void Function(BuildContext) onTap})?
  action;

  static _Wish? of(EventFit fit, DutyStore store) {
    final isWished = fit.kind == EventFitKind.wished;
    if (!isWished && fit.kind != EventFitKind.open) return null;
    final plan = fit.plan;
    final roster = store.roster.value;
    final days = [
      for (var i = 0; i <= plan.nights; i++) DutyRoster.dayAfter(plan.day, i),
    ];
    if (!isWished && days.every(roster.hasMonth)) {
      return _Wish(
        action: (
          icon: Icons.edit_calendar_rounded,
          label: '근무 적기',
          onTap: (context) => unawaited(DutyDaySheet.show(context, plan.day)),
        ),
      );
    }
    final today = OwnDays.today();
    final deadline =
        store.wishDeadlines[DateTime.utc(plan.day.year, plan.day.month)];
    final isLate = deadline != null && deadline.isBefore(today);
    void wish(bool wished) {
      HapticFeedback.selectionClick();
      for (final day in days) {
        store.setWishedOff(day, wished);
      }
    }

    return _Wish(
      note: deadline != null && !isLate
          ? '희망 오프는 ${DutyWords.date(deadline)}까지 신청해요'
          : isWished
          ? null
          : '근무표를 넣으면 갈 수 있는지 알려드려요',
      action: isWished
          ? (
              icon: Icons.heart_broken_outlined,
              label: '표시 지우기',
              onTap: (_) => wish(false),
            )
          : isLate || !plan.day.isAfter(today)
          ? null
          : (
              icon: Icons.favorite_border_rounded,
              label: '희망 오프로 표시',
              onTap: (_) => wish(true),
            ),
    );
  }
}

/// The duties of the days around an event, with its own marked.
class _Days extends StatelessWidget {
  const _Days(this.fit, {required this.roster});

  final EventFit fit;
  final DutyRoster roster;

  static const _shown = 7;

  /// The days of [plan] in the middle of a week.
  static List<DateTime> around(Plan plan) => [
    for (var i = 0; i < _shown; i++)
      DutyRoster.dayAfter(plan.day, i - (_shown - 1 - plan.nights) ~/ 2),
  ];

  @override
  Widget build(BuildContext context) {
    final plan = fit.plan;
    final days = around(plan);
    if (days.every((day) => roster.typeOn(day) == null)) {
      return const SizedBox.shrink();
    }
    final before = plan.day.difference(days.first).inDays;
    final after = _shown - 1 - plan.nights - before;
    final today = OwnDays.today();
    return Padding(
      padding: const EdgeInsets.only(top: 14, right: 4),
      child: Semantics(
        label: [
          for (final day in days)
            '${day.day}일 ${roster.typeOn(day)?.name ?? '근무 모름'}',
        ].join(', '),
        excludeSemantics: true,
        child: Stack(
          children: [
            Positioned.fill(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (before > 0) Spacer(flex: before),
                  Expanded(
                    flex: plan.nights + 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: fit.kind.lookIn(context).surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  if (after > 0) Spacer(flex: after),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 6, 0, 5),
              child: Column(
                children: [
                  DutyStrip(
                    days: days,
                    cell: (day) => StripDate(day, today: today),
                  ),
                  const SizedBox(height: 3),
                  DutyStrip(
                    days: days,
                    cell: (day) =>
                        roster.typeOn(day) == null &&
                            roster.wishes.contains(day)
                        ? SizedBox(
                            height: 36,
                            child: Icon(
                              Icons.favorite_rounded,
                              size: 15,
                              color: context.colors.accent,
                            ),
                          )
                        : StripDuty(roster.typeOn(day), height: 32, gap: 3),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
