import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/free_time.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_role_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/duty_strip.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/main/controllers/main_view_controller.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What somebody sent me, or whose code I scanned: who it is, when both of us
/// are off, and a button that makes us friends.
class ReceivedLinkSheet extends StatefulWidget {
  const ReceivedLinkSheet({super.key, required this.token});

  static Future<void> show(BuildContext context, String token) =>
      ConditionSheet.show(context, (_) => ReceivedLinkSheet(token: token));

  final String token;

  @override
  State<ReceivedLinkSheet> createState() => _ReceivedLinkSheetState();
}

class _ReceivedLinkSheetState extends State<ReceivedLinkSheet>
    with SignInRefresh {
  final _service = Get.find<FriendService>();
  final _name = MyNameEditor();

  /// Null while it is being opened.
  RequestResult<FriendLinkPreview>? _opened;
  bool _isBusy = false;

  /// The person was about to become friends when the login came up.
  bool _goesOn = false;

  /// The new friend, or null as long as they have to say yes.
  RequestSuccess<int?>? _accepted;

  @override
  void initState() {
    super.initState();
    _name.addListener(_changed);
    unawaited(_name.load());
    unawaited(_open());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_opened != null) setState(() => _opened = null);
    final result = await _service.api.openLink(widget.token);
    if (mounted) setState(() => _opened = result);
  }

  void _signIn() {
    _goesOn = true;
    unawaited(Get.toNamed<void>(Routes.LOGIN));
  }

  /// Goes on with what the login was for. Somebody new says first what others
  /// are to call them.
  @override
  void onSignedIn() => unawaited(_goOn());

  Future<void> _goOn() async {
    // It may be my own link, or somebody's I blocked.
    await Future.wait([_name.load(), _open()]);
    if (!mounted || !_goesOn) return;
    _goesOn = false;
    if (_opened case RequestSuccess(:final data)
        when !data.isMine && !_asksName) {
      await _accept();
    }
  }

  /// Until then the account's nickname is what others see.
  bool get _asksName => !(_service.profile.value?.isChosen ?? false);

  Future<void> _accept() async {
    setState(() => _isBusy = true);
    final result = await _name.save()
        ? await _service.acceptLink(widget.token)
        : null;
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        HapticFeedback.mediumImpact();
        setState(() => _accepted = result);
      case RequestFail(:final response, :final serverFail):
        // Somebody else was faster, or it ran out.
        if (response?.statusCode == HttpStatus.notFound) {
          setState(() => _opened = result);
        } else {
          AppUtils.showSnackBar(
            serverFail?.message ?? '친구가 되지 못했어요. 잠시 뒤 다시 해 주세요',
          );
        }
      case null:
        break;
    }
  }

  void _close() => Navigator.of(context).pop();

  Future<void> _seeTogether() async {
    bool isNurse() =>
        Get.find<DutyStore>().settings.value.role == DutyRole.nurse;
    _close();
    // Friends have their page beside the roster, and a link does not decide
    // that somebody is a nurse.
    if (!isNurse()) await DutyRoleSheet.show(Get.context!);
    if (isNurse()) {
      MainViewController.showTab(MainViewController.dutyFriends);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final isSignedIn = _service.isSignedIn.value;
    // Read here: what is asked for changes with it.
    final asksName = _asksName;
    return switch (_opened) {
      null => const ConditionSheet(
        title: '친구가 보낸 링크',
        note: '누가 보냈는지 보고 있어요',
        applyLabel: '친구 되기',
        isBusy: true,
        onApply: _nothing,
        children: [SizedBox(height: 4)],
      ),
      RequestFail(:final response)
          when response?.statusCode == HttpStatus.notFound =>
        ConditionSheet(
          title: '닫혔거나 없는 링크예요',
          note: '한 사람이 열면 닫히는 링크도 있어요',
          applyLabel: '확인',
          onApply: _close,
          children: const [
            RecordNote('친구에게 새 링크를 보내 달라고 해 주세요.', top: 0),
            SizedBox(height: 4),
          ],
        ),
      RequestFail() => ConditionSheet(
        title: '링크를 열지 못했어요',
        note: '연결을 확인하고 다시 해 주세요',
        applyLabel: '다시 열기',
        onApply: () => unawaited(_open()),
        children: const [SizedBox(height: 4)],
      ),
      RequestSuccess(:final data) when data.isMine => ConditionSheet(
        title: '내가 만든 링크예요',
        note: '친구가 이 링크를 누르면 서로 친구가 돼요',
        applyLabel: '확인',
        onApply: _close,
        children: const [SizedBox(height: 4)],
      ),
      RequestSuccess(:final data) => switch (_accepted?.data) {
        final friendId? => FriendsMade(
          names: [data.ownerName],
          friendIds: [friendId],
          onDone: () => unawaited(_seeTogether()),
        ),
        null when _accepted != null => ConditionSheet(
          title: '친구 요청을 보냈어요',
          note: '${data.ownerName}님이 확인하면 친구가 돼요',
          applyLabel: '확인',
          onApply: _close,
          children: const [
            RecordNote('친구가 되면 알림함에 알려 드려요.', top: 0),
            SizedBox(height: 4),
          ],
        ),
        null => _invitation(
          data,
          isSignedIn: isSignedIn,
          asksName: isSignedIn && asksName,
        ),
      },
    };
  });

  static void _nothing() {}

  Widget _invitation(
    FriendLinkPreview link, {
    required bool isSignedIn,
    required bool asksName,
  }) => ConditionSheet(
    leading: FriendFace(name: link.ownerName, id: link.ownerName.hashCode),
    title: '${link.ownerName}님이 근무를 같이 보자고 해요',
    note: link.isInstant
        ? '친구가 되면 서로 근무와 쉬는 날이 보여요'
        : '${link.ownerName}님이 확인하면 친구가 돼요',
    isBusy: _isBusy,
    canApply: !asksName || _name.text.trim().isNotEmpty,
    applyLabel: isSignedIn ? '친구 되기' : '로그인하고 친구 되기',
    onApply: isSignedIn ? () => unawaited(_accept()) : _signIn,
    children: [
      if (!link.roster.isEmpty) ...[_Week(link), const SizedBox(height: 14)],
      if (asksName) ...[MyNameField(_name), const SizedBox(height: 4)],
      RecordNote(
        isSignedIn
            ? '개인 일정은 보이지 않아요. 보이는 것은 언제든 바꿀 수 있어요.'
            : '서로의 근무를 주고받고 누구에게 보일지는 계정으로 정해요. '
                  '개인 일정은 보이지 않아요.',
        top: asksName ? 10 : 0,
      ),
      const SizedBox(height: 4),
    ],
  );
}

/// Their coming week, over mine where I have one.
class _Week extends StatelessWidget {
  const _Week(this.link);

  final FriendLinkPreview link;

  /// It has no number before we are friends.
  static const _them = 0;

  /// The first of [days] both of us have off, or else some hours on. Today is
  /// too late to ask, as it is once we are friends.
  static ({DateTime day, FreeTime time})? _next(
    Together together,
    List<DateTime> days,
  ) {
    ({DateTime day, FreeTime time})? next;
    for (final day in days.skip(1)) {
      final time = together.on(day, const [_them]).time;
      if (time == null) continue;
      if (time.isWholeDay) return (day: day, time: time);
      next ??= (day: day, time: time);
    }
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final together = Together(
      now: Get.find<DutySpaceController>().readNow(),
      roster: Get.find<DutyStore>().roster.value,
      rosters: {_them: link.roster},
    );
    final days = together.days.take(7).toList();
    final nameWidth = DutyStrip.nameWidthOf(context);
    final next = _next(together, days);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (next != null) ...[
          TimeTogetherCard(
            eyebrow: next.time.isWholeDay ? '같이 쉬는 날' : '볼 수 있는 때',
            title:
                '${DutyWords.dateWithWeekday(next.day)} '
                '${FriendWords.free(next.time)}',
          ),
          const SizedBox(height: 14),
        ],
        DutyStrip(
          days: days,
          nameWidth: nameWidth,
          cell: (day) => StripDate(day, today: together.today, size: 13),
        ),
        for (final (name, roster) in [
          (link.ownerName, link.roster),
          if (together.knowsMine) ('나', together.mine),
        ])
          DutyStrip(
            days: days,
            nameWidth: nameWidth,
            name: StripName(name),
            cell: (day) => StripDuty(roster.typeOn(day)),
          ),
      ],
    );
  }
}
