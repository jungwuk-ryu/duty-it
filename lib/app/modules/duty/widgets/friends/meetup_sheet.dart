import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_actions.dart';
import 'package:duty_it/app/core/utils/undo_window.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/device_calendar_save.dart';
import 'package:duty_it/app/widgets/snack_action.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Asks friends about a day, or puts one down with them, and tells what they
/// said.
class MeetupSheet extends StatefulWidget {
  const MeetupSheet({super.key, required this.day, this.chosen = const {}});

  /// Opens [day] with those of [chosen] picked who could come.
  static Future<void> show(
    BuildContext context,
    DateTime day, {
    Iterable<Friend> chosen = const [],
  }) => ConditionSheet.show(
    context,
    (_) =>
        MeetupSheet(day: day, chosen: {for (final friend in chosen) friend.id}),
  );

  final DateTime day;
  final Set<int> chosen;

  /// The server asks no more at once.
  static const maxGuests = 100;

  @override
  State<MeetupSheet> createState() => _MeetupSheetState();
}

class _MeetupSheetState extends State<MeetupSheet> {
  final _service = Get.find<FriendService>();
  final _store = Get.find<DutyStore>();
  final _now = Get.find<DutySpaceController>().readNow();
  late final Set<int> _picked;
  bool _isBusy = false;

  Meetup? get _meetup => _service.book.value.meetups.on(widget.day);

  Together get _together => Together(
    now: _now,
    roster: _store.roster.value,
    rosters: _service.book.value.rosters,
  );

  @override
  void initState() {
    super.initState();
    final together = _together;
    _picked = {
      if (_meetup case final meetup?)
        for (final guest in meetup.guests) guest.friendId
      else
        for (final id in widget.chosen)
          if (together.on(widget.day, [id]).time != null) id,
    };
  }

  void _toggle(int id) {
    if (!_picked.contains(id) && _picked.length >= MeetupSheet.maxGuests) {
      AppUtils.showSnackBar('한 번에 ${MeetupSheet.maxGuests}명까지 물어볼 수 있어요');
      return;
    }
    setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));
  }

  Future<void> _save({required bool isSettled}) async {
    final book = _service.book.value;
    final before = book.meetups.on(widget.day);
    final mine = _together.on(widget.day, const []).time;
    setState(() => _isBusy = true);
    final result = await _service.saveMeetup(
      Meetup(
        day: widget.day,
        isSettled: isSettled,
        freeFrom: MeetupHours.fromOf(mine),
        freeUntil: MeetupHours.untilOf(mine),
        guests: [
          for (final id in _picked)
            if (book.friend(id) case final friend?)
              MeetupGuest(friendId: id, name: friend.name),
        ],
      ),
    );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result is! RequestSuccess<Meetup>) {
      AppUtils.showSnackBar('보내지 못했어요. 잠시 뒤 다시 해 주세요');
      return;
    }
    final navigator = Navigator.of(context);
    final page = navigator.context;
    navigator.pop();
    final meetup = result.data;
    if (!meetup.isSettled) {
      AppUtils.showSnackBar(
        before == null ? '${meetup.guests.length}명에게 물어봤어요' : '바꾼 대로 보냈어요',
      );
      return;
    }
    AppUtils.showSnackBar(
      before?.isSettled ?? false ? '바꾼 대로 알렸어요' : '약속을 적고 친구에게 알렸어요',
      duration: const Duration(seconds: 5),
      mainButton: SnackAction(
        label: '캘린더에 저장',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          if (page.mounted) unawaited(saveMeetupToPhone(page, meetup));
        },
      ),
    );
  }

  void _cancel(Meetup meetup) {
    Navigator.of(context).pop();
    _service.cancelMeetup(meetup);
    AppUtils.showSnackBar(
      meetup.isSettled ? '약속을 취소했어요' : '물어본 것을 취소했어요',
      duration: UndoWindow.time,
      mainButton: SnackAction(
        label: '되돌리기',
        onTap: () {
          if (Get.isSnackbarOpen) Get.closeCurrentSnackbar();
          _service.undo.undo();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final book = _service.book.value;
    final meetup = book.meetups.on(widget.day);
    final together = _together;
    final day = widget.day;
    final mine = together.mine.typeOn(day);
    final myTime = together.on(day, const []);

    final asked = {
      for (final guest in meetup?.guests ?? const <MeetupGuest>[])
        guest.friendId: guest,
    };
    final others = book.friends.where(
      (friend) => !asked.containsKey(friend.id),
    );
    final meeting = together.meetingOn(day, others);
    final unsure = [
      if (myTime.time != null)
        for (final friend in others)
          if (!together.on(day, [friend.id]).isKnown) friend,
    ];
    final isSettled = meetup?.isSettled ?? false;
    final hasChanged =
        meetup != null &&
        !(_picked.length == asked.length && _picked.every(asked.containsKey));
    final names = [
      for (final id in _picked)
        if (book.friend(id) case final friend?) friend.name,
    ];

    FriendRow row(Friend friend, String note) => FriendRow(
      face: FriendFace(name: friend.name, id: friend.id),
      name: friend.name,
      note: note,
      isChecked: _picked.contains(friend.id),
      onTap: () => _toggle(friend.id),
    );

    return ConditionSheet(
      title: isSettled
          ? '${DutyWords.dateWithWeekday(day)} 약속'
          : '${DutyWords.dateWithWeekday(day)}에 볼 사람',
      note: [
        if (mine != null) '나는 ${mine.name}',
        switch (myTime.time) {
          final time? => '${MeetupHours.spoken(time)} 비어요',
          _ when myTime.isKnown => '볼 시간이 없는 날이에요',
          _ => '내 근무를 아직 몰라요',
        },
      ].join(' · '),
      isBusy: _isBusy,
      canApply:
          names.isNotEmpty && (meetup == null || hasChanged || !isSettled),
      applyLabel: names.isEmpty
          ? '친구를 골라 주세요'
          : meetup == null
          ? '${names.length}명에게 물어보기'
          : hasChanged
          ? '바꾼 대로 보내기'
          : isSettled
          ? '친구를 더하거나 뺄 수 있어요'
          : '약속으로 정하기',
      onApply: meetup != null && !hasChanged && isSettled
          ? null
          : () => unawaited(
              _save(isSettled: isSettled || meetup != null && !hasChanged),
            ),
      footer: _Foot(
        text: meetup == null && names.isNotEmpty
            ? MeetupHours.question(
                day,
                from: MeetupHours.fromOf(myTime.time),
                until: MeetupHours.untilOf(myTime.time),
              )
            : null,
        actions: [
          if (meetup == null && names.isNotEmpty)
            DutyCardButton(
              icon: Icons.event_available_rounded,
              label: '묻지 않고 약속으로 적기',
              onTap: () {
                if (!_isBusy) unawaited(_save(isSettled: true));
              },
            ),
          if (meetup != null && isSettled)
            DutyCardButton(
              icon: Icons.edit_calendar_rounded,
              label: '캘린더에 저장',
              onTap: () => unawaited(saveMeetupToPhone(context, meetup)),
            ),
          if (meetup != null)
            DutyCardButton(
              icon: Icons.close_rounded,
              label: isSettled ? '약속 취소' : '물어본 것 취소',
              onTap: () {
                if (!_isBusy) _cancel(meetup);
              },
            ),
        ],
      ),
      children: [
        if (asked.isNotEmpty) ...[
          RowsHeading(isSettled ? '만나기로 한 친구' : '물어본 친구', count: asked.length),
          for (final guest in asked.values)
            FriendRow(
              face: FriendFace(name: guest.name, id: guest.friendId),
              name: guest.name,
              note: switch (guest.comes) {
                true => '좋아요',
                false => '어려워요',
                null when isSettled => '약속을 알렸어요',
                null => '답을 기다리고 있어요',
              },
              isChecked: _picked.contains(guest.friendId),
              onTap: () => _toggle(guest.friendId),
            ),
        ],
        if (meeting.whole.isNotEmpty) ...[
          RowsHeading('종일 같이 쉬어요', count: meeting.whole.length),
          for (final friend in meeting.whole) row(friend, '하루 종일'),
        ],
        if (meeting.part.isNotEmpty) ...[
          RowsHeading('몇 시간 볼 수 있어요', count: meeting.part.length),
          for (final (:friend, :time) in meeting.part)
            row(friend, FriendWords.free(time)),
        ],
        if (unsure.isNotEmpty) ...[
          RowsHeading('이날 근무를 몰라요', count: unsure.length),
          for (final friend in unsure) row(friend, '물어보면 알 수 있어요'),
        ],
        if (asked.isEmpty && !meeting.hasAnybody && unsure.isEmpty)
          RecordNote(
            !myTime.isKnown
                ? '내 근무표를 넣으면 이날 볼 수 있는 친구를 찾아드려요'
                : '이날 같이 시간이 나는 친구가 없어요',
            top: 6,
          ),
      ],
    );
  });
}

/// The hours of a meetup, as the server takes them and as friends read them.
abstract final class MeetupHours {
  /// The morning is not said, nor is the late evening.
  static const _morning = 9 * 60;
  static const _late = 23 * 60;

  static int? fromOf(FreeTime? time) =>
      time == null || time.isWholeDay || time.from <= _morning
      ? null
      : time.from;

  static int? untilOf(FreeTime? time) =>
      time == null || time.isWholeDay || time.until >= _late
      ? null
      : time.until;

  /// `하루 종일`, `18:30부터`, `15:00 전까지`, `11:00부터 16:30까지`.
  static String spokenOf(
    int? from,
    int? until, {
    String Function(int minute) clock = DutyWords.clock,
  }) => switch ((from, until)) {
    (null, null) => '하루 종일',
    (final from?, null) => '${clock(from)}부터',
    (null, final until?) => '${clock(until)} 전까지',
    (final from?, final until?) => '${clock(from)}부터 ${clock(until)}까지',
  };

  static String spoken(FreeTime time) => spokenOf(fromOf(time), untilOf(time));

  /// `14시`, `14시 30분`.
  static String _oclock(int minute) =>
      '${minute ~/ 60}시${minute % 60 == 0 ? '' : ' ${minute % 60}분'}';

  /// What friends are sent, in the very words the server puts it in.
  static String question(DateTime day, {int? from, int? until}) =>
      '${DutyWords.date(day)}${DutyWords.weekday(day)}에 볼래? '
      '나는 ${spokenOf(from, until, clock: _oclock)} 비어.';
}

/// The message about to go out, and what else can be done.
class _Foot extends StatelessWidget {
  const _Foot({required this.text, required this.actions});

  final String? text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (text != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: DutyColors.of(context).okSurface,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(4),
                ),
              ),
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: '보낼 말, $text',
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ),
          ),
        if (actions.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: actions),
      ],
    );
  }
}

/// Puts [meetup] into a calendar of the phone, which keeps it whatever becomes
/// of the friendship.
Future<void> saveMeetupToPhone(BuildContext context, Meetup meetup) =>
    _saveToPhone(
      context,
      day: meetup.day,
      from: meetup.freeFrom,
      until: meetup.freeUntil,
      names: [
        for (final guest in meetup.guests)
          if (guest.comes != false) guest.name,
      ],
    );

Future<void> saveInvitationToPhone(
  BuildContext context,
  Invitation invitation,
) => _saveToPhone(
  context,
  day: invitation.day,
  from: invitation.freeFrom,
  until: invitation.freeUntil,
  names: [invitation.name],
);

Future<void> _saveToPhone(
  BuildContext context, {
  required DateTime day,
  required int? from,
  required int? until,
  required List<String> names,
}) async {
  // Hours nobody named are not made up: such a day is taken as a whole.
  final isAllDay = from == null || until == null;
  DateTime at(int minute) =>
      day.add(Duration(minutes: minute)).subtract(const Duration(hours: 9));
  final result = await DeviceCalendarSave.save(
    context,
    id: 'meetup:${AppUtils.formatIsoDate(day)}',
    noun: '약속',
    draft: EventCalendarDraft(
      title: '${FriendWords.names(names)}과 약속',
      description: '듀잇에서 잡은 약속이에요.',
      start: isAllDay ? DateTime(day.year, day.month, day.day) : at(from),
      end: isAllDay ? DateTime(day.year, day.month, day.day + 1) : at(until),
      isAllDay: isAllDay,
    ),
  );
  switch (result.outcome) {
    case DeviceCalendarOutcome.saved:
      AppUtils.showSnackBar('캘린더에 저장했어요');
    case DeviceCalendarOutcome.alreadySaved:
      AppUtils.showSnackBar('이미 캘린더에 있어요');
    case DeviceCalendarOutcome.failed:
      AppUtils.showSnackBar('캘린더에 저장하지 못했어요');
    case DeviceCalendarOutcome.declined:
      break;
  }
}
