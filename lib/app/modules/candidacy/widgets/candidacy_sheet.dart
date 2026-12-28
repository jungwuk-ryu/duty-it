import 'dart:async';

import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/candidacy_standing.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/utils/web_page.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_actions.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_track.dart';
import 'package:duty_it/app/modules/candidacy/widgets/candidacy_words.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/day_pick_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/alert_reach.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// An application: what has been, what comes next and when, and the number to
/// look the results up by.
class CandidacySheet extends StatefulWidget {
  const CandidacySheet(this.postingId, {super.key, this.isOverPosting = false});

  static Future<void> show(
    BuildContext context,
    int postingId, {
    bool isOverPosting = false,
  }) => ConditionSheet.show(
    context,
    (_) => CandidacySheet(postingId, isOverPosting: isOverPosting),
  );

  final int postingId;

  /// Whether the posting's own page lies below.
  final bool isOverPosting;

  /// As long as the server lets a number be.
  static const maxNumberLength = 20;

  @override
  State<CandidacySheet> createState() => _CandidacySheetState();
}

class _CandidacySheetState extends State<CandidacySheet> with SignInRefresh {
  final _book = Get.find<CandidacyBook>();
  late final _number = TextEditingController(
    text: _book.examNumbers.value[_id],
  );
  late final AppLifecycleListener _lifecycle;

  int get _id => widget.postingId;

  /// What would keep an alarm from them.
  AlertBarrier? _barrier;

  @override
  void initState() {
    super.initState();
    // Back from the system's settings, something may have changed there.
    _lifecycle = AppLifecycleListener(onResume: _lookForBarrier);
    unawaited(_lookForBarrier());
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _number.dispose();
    super.dispose();
  }

  @override
  void onSignedIn() => setState(() {});

  Future<void> _lookForBarrier({bool asks = false}) async {
    final barrier = await AlertReach.barrier(
      requestPermission: () => asks
          ? Permission.notification.request()
          : Permission.notification.status,
      pushTurnedOff: AlertReach.appPushTurnedOff,
    );
    if (mounted && barrier != _barrier) setState(() => _barrier = barrier);
  }

  void _setApplied(Candidacy candidacy, bool hasApplied) {
    _book.setApplied(_id, hasApplied);
    if (hasApplied && candidacy.alarm && _book.isLookedAfter) {
      unawaited(_lookForBarrier(asks: true));
    }
  }

  Future<void> _toggleAlarm(Candidacy candidacy) async {
    final isOn = !candidacy.alarm;
    _book.save(candidacy.copyWith(alarm: isOn));
    if (isOn) await _lookForBarrier(asks: true);
  }

  void _pickApplied(Candidacy candidacy) {
    final today = _book.today;
    unawaited(
      DayPickSheet.show(
        context,
        DayPickSheet(
          title: '지원한 날',
          today: today,
          first: DateTime.utc(today.year - 1, today.month, today.day),
          last: today,
          selected: candidacy.appliedOn,
          color: context.colors.calendarViolet,
          onPick: (day) => _book.save(candidacy.copyWith(appliedOn: () => day)),
        ),
      ),
    );
  }

  void _pick(Candidacy candidacy, SelectionStep step) {
    final today = _book.today;
    final days = candidacy.schedule[step];
    final posted = _posted?[step];
    final isElsewhere = posted != null && posted != days;
    void put(SelectionDays? days, {required bool isOwn}) =>
        _book.save(candidacy.on(step, days, isOwn: isOwn));
    unawaited(
      DayPickSheet.show(
        context,
        DayPickSheet(
          title: '${_book.nameOf(_id)} ${step.label}',
          note: days != null && !days.isOneDay
              ? '공고에는 ${CandidacyWords.days(days)}이에요. '
                    '내 날짜를 고르면 그날만 남아요'
              : null,
          today: today,
          first: DateTime.utc(today.year - 1, today.month, today.day),
          last: DateTime.utc(today.year + 2, today.month, today.day),
          selected: days != null && days.isOneDay ? days.first : null,
          shown: days?.first ?? posted?.first ?? _near(candidacy, step),
          color: context.colors.calendarViolet,
          marks: _otherInterviews(),
          marksNote: '점은 다른 곳 면접이에요',
          onPick: (day) => put(SelectionDays(day), isOwn: true),
          choices: [
            if (isElsewhere)
              (
                icon: Icons.article_outlined,
                label: '공고 날짜로 (${CandidacyWords.shortDays(posted)})',
                onTap: () => put(posted, isOwn: false),
              ),
            if (days != null)
              (
                icon: Icons.event_busy_rounded,
                label: '아직 몰라요',
                // Without a day in the posting there is none to keep out.
                onTap: () => put(null, isOwn: posted != null),
              ),
          ],
        ),
      ),
    );
  }

  /// A day that is known, to begin looking from: what comes before [step], or
  /// the deadline.
  DateTime? _near(Candidacy candidacy, SelectionStep step) {
    for (final before
        in SelectionStep.values.take(step.index).toList().reversed) {
      if (candidacy.schedule[before] case final days?) return days.last;
    }
    final deadline = _book.deadlineOf(_id);
    return deadline == null || deadline.isBefore(_book.today) ? null : deadline;
  }

  SelectionSchedule? get _posted =>
      _book.postings.value[_id]?.selectionSchedule;

  Map<DateTime, DayMark> _otherInterviews() => {
    for (final MapEntry(key: id, value: other)
        in _book.candidacies.value.entries)
      if (id != _id)
        if (other.schedule[SelectionStep.interview] case final days?)
          for (
            var day = days.first;
            !day.isAfter(days.last);
            day = day.add(const Duration(days: 1))
          )
            day: (
              color: context.colors.violet,
              label: '${_book.nameOf(id)} 면접',
            ),
  };

  @override
  Widget build(BuildContext context) => Obx(() {
    final candidacy = _book.candidacies.value[_id];
    // Taken off the list meanwhile, on another phone.
    if (candidacy == null) return const SizedBox(height: 120);
    final today = _book.today;
    final standing = _book.standingOf(candidacy, today);
    final posting = _book.postings.value[_id];
    final hasApplied = candidacy.hasApplied;
    final stops = standing.stops;
    final offersAlarms = hasApplied && _book.offersCare;
    return ConditionSheet(
      title: _book.nameOf(_id),
      note: _book.titleOf(_id),
      footer: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (!widget.isOverPosting && posting != null)
            DutyCardButton(
              icon: Icons.article_outlined,
              label: '공고 보기',
              onTap: () => unawaited(
                Get.toNamed<void>(
                  Routes.JOB_DETAIL,
                  arguments: {'jobRx': posting.obs},
                ),
              ),
            ),
          DutyCardButton(
            icon: Icons.playlist_remove_rounded,
            label: '목록에서 빼기',
            onTap: () {
              Navigator.of(context).pop();
              CandidacyActions.remove(_id);
            },
          ),
        ],
      ),
      children: [
        AppSegmentedControl<bool>(
          segments: const [
            AppSegment(value: false, label: '준비 중'),
            AppSegment(value: true, label: '지원했어요'),
          ],
          selected: hasApplied,
          onSelected: (value) => _setApplied(candidacy, value),
        ),
        const SizedBox(height: 18),
        _Stop(
          stop: stops.first,
          name: hasApplied ? '지원한 날' : '지원 마감',
          countdown: hasApplied ? null : standing.countdown,
          note: hasApplied
              ? _ago(candidacy.appliedOn!, today)
              : standing.deadline == null
              ? posting?.closeLabel
              : '공고에 적힌 날이에요',
          onTap: hasApplied ? () => _pickApplied(candidacy) : null,
        ),
        for (final (index, step) in SelectionStep.values.indexed)
          _Stop(
            stop: stops[index + 1],
            name: step.label,
            countdown: standing.next == step ? standing.countdown : null,
            note: CandidacyWords.sourceOf(
              candidacy,
              step,
              posted: _posted?[step],
            ),
            warning: step == SelectionStep.interview
                ? _clashOf(candidacy, today)
                : null,
            hint: step == SelectionStep.interview
                ? _dutyOn(candidacy.schedule[step], today)
                : null,
            isLast: step == SelectionStep.values.last,
            onTap: () => _pick(candidacy, step),
          ),
        if (posting != null) _Caution(posting: posting),
        if (hasApplied) ...[
          const SizedBox(height: 14),
          LabeledField(
            label: '수험번호',
            child: DutyTextField(
              label: '수험번호',
              controller: _number,
              hint: '받으면 적어 두세요',
              maxLength: CandidacySheet.maxNumberLength,
              onChanged: (text) => _book.saveExamNumber(_id, text),
            ),
          ),
          const RecordNote('이 폰에만 저장하고, 캘린더에 같이 보여요', top: 6),
        ],
        if (offersAlarms) ...[
          const SizedBox(height: 14),
          SettingsCard(
            child: _book.isLookedAfter
                ? SettingsToggleTile(
                    icon: Icons.notifications_none_rounded,
                    title: '발표와 면접 알림',
                    subtitle: switch (_barrier) {
                      _ when !candidacy.alarm => '꺼져 있어요',
                      AlertBarrier.device => '기기 설정에서 알림을 허용해야 와요',
                      AlertBarrier.app => '앱 설정에서 푸시 알림을 켜야 와요',
                      null => '발표 날 아침, 면접 전날 저녁에',
                    },
                    checked: candidacy.alarm,
                    onToggle: () => _toggleAlarm(candidacy),
                  )
                : SettingsTile(
                    icon: Icons.notifications_none_rounded,
                    title: '발표와 면접 알림',
                    subtitle: '로그인하면 알려드려요',
                    trailing: const SettingsChevron(),
                    onTap: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
                  ),
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
  });

  static String _ago(DateTime day, DateTime today) =>
      switch (today.difference(day).inDays) {
        <= 0 => '오늘',
        1 => '어제',
        final days => '$days일 전',
      };

  /// `이날 이음종합병원 면접도 있어요`.
  String? _clashOf(Candidacy candidacy, DateTime today) {
    final others = {
      for (final clash in InterviewClash.among(
        _book.candidacies.value.values,
        today: today,
      ))
        if (clash.postings.contains(_id))
          for (final id in clash.postings)
            if (id != _id) _book.nameOf(id),
    };
    if (others.isEmpty) return null;
    final isOneDay =
        candidacy.schedule[SelectionStep.interview]?.isOneDay ?? true;
    return '${isOneDay ? '이날' : '이 기간에'} ${others.join(', ')} 면접도 있어요';
  }

  /// What a nurse has on the day itself: `이날은 나이트예요`.
  String? _dutyOn(SelectionDays? days, DateTime today) {
    if (days == null || !days.isOneDay || days.first.isBefore(today)) {
      return null;
    }
    final store = Get.find<DutyStore>();
    if (store.settings.value.role != DutyRole.nurse) return null;
    final type = store.roster.value.typeOn(days.first);
    if (type == null) return null;
    return '이날은 ${type.name}${KoreanParticle.isA(type.name)}';
  }
}

/// One stop of the way, over the next, with its day to change.
class _Stop extends StatelessWidget {
  const _Stop({
    required this.stop,
    required this.name,
    required this.onTap,
    this.countdown,
    this.note,
    this.warning,
    this.hint,
    this.isLast = false,
  });

  final CandidacyStop stop;
  final String name;

  /// How long until then, for what comes next.
  final String? countdown;
  final String? note;

  /// What to look out for on that day, and what else there is to it.
  final String? warning;
  final String? hint;
  final bool isLast;

  /// Null for a day that is not theirs to change.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final days = stop.days;
    final date = days == null ? null : CandidacyWords.days(days);
    Widget line(String text, {Color? color, IconData? icon}) => Padding(
      padding: const EdgeInsets.only(top: 1),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2.5),
              child: Icon(icon, size: 14, color: color, applyTextScaling: true),
            ),
            const SizedBox(width: 3),
          ],
          Expanded(
            child: Text(
              AppUtils.keepWords(text),
              semanticsLabel: text,
              style: TextStyle(
                color: color ?? colors.muted,
                fontSize: 13,
                fontWeight: color == null ? FontWeight.w400 : FontWeight.w600,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: StopDot.size,
            child: Column(
              children: [
                const SizedBox(height: 3),
                StopDot(isOver: stop.isOver, isNext: stop.isNext),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 3,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      decoration: BoxDecoration(
                        color: stop.isOver ? colors.violet : colors.border,
                        borderRadius: BorderRadius.circular(1.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 4 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: name),
                        if (countdown != null)
                          TextSpan(
                            text: '  $countdown',
                            style: TextStyle(color: colors.violet),
                          ),
                      ],
                    ),
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.2,
                      height: 1.4,
                    ),
                  ),
                  if (note case final note?) line(note),
                  if (warning case final warning?)
                    line(
                      warning,
                      color: duty.warnSurfaceInk,
                      icon: Icons.bolt_rounded,
                    ),
                  if (hint case final hint?)
                    line(
                      hint,
                      color: colors.secondaryText,
                      icon: Icons.badge_outlined,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          // One under the other, as wide as the longest of them.
          Align(
            alignment: Alignment.topRight,
            child: _DateButton(
              date: date,
              label: '$name ${date ?? '날짜 넣기'}',
              onTap: onTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.date,
    required this.label,
    required this.onTap,
  });

  final String? date;

  /// What a screen reader calls it.
  final String label;

  /// Null for a day that is not theirs to change, which is plain text.
  final VoidCallback? onTap;

  static const _size = Size(120, 44);

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (onTap == null) {
      return ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: _size.width,
          minHeight: _size.height,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            date ?? '',
            style: TextStyle(
              color: colors.text,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
    }
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: date == null ? colors.secondaryText : colors.text,
        backgroundColor: colors.mutedSurface,
        minimumSize: _size,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: Text(date ?? '날짜 넣기', semanticsLabel: label),
    );
  }
}

/// How far the posting can still be relied on, with the way to the place's own
/// page.
class _Caution extends StatelessWidget {
  const _Caution({required this.posting});

  final JobPosting posting;

  @override
  Widget build(BuildContext context) {
    final checked = posting.isActive && !posting.isClosed
        ? posting.checkedAt
        : null;
    final link = posting.externalPostingUri;
    final words = checked != null
        ? '${DutyWords.date(checked)}에 공고를 다시 확인했어요.'
        : posting.isActive && !posting.isClosed
        ? '발표가 가까워지면 공고에서 한 번 더 확인해 주세요.'
        : '모집이 끝난 공고라 날짜가 바뀌면 알 수 없어요. '
              '발표가 가까워지면 병원 페이지에서 한 번 더 확인해 주세요.';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RecordNote(words, top: 8),
        if (link != null && checked == null)
          TextButton.icon(
            onPressed: () => unawaited(WebPage.open('$link')),
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: const Text('공고 원문 열기'),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.link,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 44),
              textStyle: const TextStyle(
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}
