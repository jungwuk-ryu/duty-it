import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/friend_invite.dart';
import 'package:duty_it/app/core/friends/together.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/pass_link_on.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/sample_together.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Sends something to friends who are not here: a link that makes friends of
/// those who have the app, or one that shows the days off to anybody else.
///
/// While the website has no page for either, it is a message instead, which
/// whoever gets it puts into the app.
class SendLinkSheet extends StatefulWidget {
  const SendLinkSheet({super.key, required this.onBack});

  /// To the other ways to add a friend.
  final VoidCallback onBack;

  @override
  State<SendLinkSheet> createState() => _SendLinkSheetState();
}

class _SendLinkSheetState extends State<SendLinkSheet> {
  final _service = Get.find<FriendService>();
  final _store = Get.find<DutyStore>();
  final _now = Get.find<DutySpaceController>().readNow();

  /// Whether a link leads anywhere.
  bool get _hasPages => _service.links.isOpen.value;
  bool _showsDuties = true;
  bool _isForMany = false;
  bool _isBusy = false;

  /// A link that did not go out yet, for the next try.
  FriendLink? _ready;

  FriendLinkKind get _kind => switch ((_showsDuties, _isForMany)) {
    (true, false) => FriendLinkKind.one,
    (true, true) => FriendLinkKind.many,
    (false, false) => FriendLinkKind.daysOffOne,
    (false, true) => FriendLinkKind.daysOffMany,
  };

  @override
  void initState() {
    super.initState();
    unawaited(_service.loadProfile());
  }

  @override
  void dispose() {
    _dropReady();
    super.dispose();
  }

  /// Nobody got it, so nobody needs it.
  void _dropReady() {
    if (_ready case final link?) unawaited(_service.links.close(link));
    _ready = null;
  }

  void _choose(VoidCallback change) => setState(() {
    change();
    _dropReady();
  });

  /// Makes a link and gives it to [pass]. Each time it is a new one: what one
  /// person opened is closed to the next.
  Future<void> _pass(Future<bool> Function(FriendLink link) pass) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    if (_ready == null) {
      final links = _service.links;
      final result = _hasPages
          ? await links.create(_kind)
          : await links.createForApp(_kind);
      if (result is RequestSuccess<FriendLink>) _ready = result.data;
      if (result is RequestFail) {
        AppUtils.showSnackBar(
          result.serverFail?.message ?? '초대를 만들지 못했어요. 잠시 뒤 다시 해 주세요',
        );
      }
    }
    if (!mounted) return _dropReady();
    if (_ready case final link? when await pass(link)) _ready = null;
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final name = _service.profile.value?.name;
    final from = name == null ? '친구가' : '$name님이';
    final line = _showsDuties ? '$from 근무를 같이 보자고 해요' : '$from 쉬는 날을 보냈어요';
    return ConditionSheet(
      onBack: widget.onBack,
      title: '카톡·문자 초대',
      note: !_hasPages
          ? '친구가 듀잇에 붙여 넣으면 이어져요'
          : _showsDuties
          ? '멀리 있어도 한 번 누르면 이어져요'
          : '앱이 없어도 바로 볼 수 있어요',
      footer: TwoButtons(
        quiet: _hasPages ? '링크 복사' : '메시지 복사',
        onQuiet: _isBusy
            ? null
            : () => unawaited(
                _pass(
                  (link) => _hasPages
                      ? copyLink(link.url)
                      : copyText(
                          FriendInvite.messageFor(link.token, line: line),
                          noun: '메시지',
                        ),
                ),
              ),
        main: '보내기',
        onMain: _isBusy
            ? null
            : () => unawaited(
                _pass(
                  (link) => _hasPages
                      ? sendLink(context, line, link.url)
                      : sendText(
                          context,
                          FriendInvite.messageFor(link.token, line: line),
                          subject: line,
                        ),
                ),
              ),
      ),
      children: [
        if (_hasPages) ...[
          AppSegmentedControl<bool>(
            segments: const [
              AppSegment(value: true, label: '간호사 친구'),
              AppSegment(value: false, label: '다른 일 하는 친구'),
            ],
            selected: _showsDuties,
            onSelected: (showsDuties) =>
                _choose(() => _showsDuties = showsDuties),
          ),
          const SizedBox(height: 14),
        ],
        if (!_hasPages)
          _Message(FriendInvite.messageFor('보낼 때 만들어져요', line: line))
        else
          _Preview(
            line: line,
            note: _showsDuties
                ? '친구가 되면 같이 쉬는 날을 볼 수 있어요'
                : '근무표를 몰라도 날짜로 알 수 있어요',
            together: Together(
              now: _now,
              roster: _store.roster.value,
              rosters: const {},
            ),
            showsDuties: _showsDuties,
          ),
        const SizedBox(height: 10),
        SettingsCard(
          child: SettingsToggleTile(
            icon: Icons.groups_outlined,
            title: '여러 명에게 보내기',
            subtitle: _isForMany ? '7일 동안 열려 있어요' : '지금은 한 사람만 쓸 수 있어요',
            checked: _isForMany,
            onToggle: () async => _choose(() => _isForMany = !_isForMany),
          ),
        ),
        RecordNote(switch (_kind) {
          FriendLinkKind.many =>
            '들어온 사람은 함께 탭에서 한 명씩 확인해요. '
                '내 근무는 친구가 된 뒤에만 보여요.',
          FriendLinkKind.daysOffOne ||
          FriendLinkKind.daysOffMany => '근무 글자 대신 쉬는 날만 보여요.',
          _ =>
            _hasPages
                ? '7일 동안 쓸 수 있어요. 내 근무는 친구가 된 뒤에만 보여요.'
                : '내 근무는 친구가 된 뒤에만 보여요.',
        }, top: 14),
        const SizedBox(height: 4),
      ],
    );
  });
}

/// What is going to stand in the chat.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    const corner = Radius.circular(20);
    return Semantics(
      container: true,
      label: '받는 사람에게 보이는 메시지',
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: const BorderRadius.only(
            topLeft: corner,
            topRight: corner,
            bottomLeft: corner,
            // Where it comes out of me.
            bottomRight: Radius.circular(5),
          ),
        ),
        child: Text(
          AppUtils.keepWords(text),
          semanticsLabel: text,
          style: TextStyle(color: colors.text, fontSize: 14.5, height: 1.5),
        ),
      ),
    );
  }
}

/// What they will see, before it is on its way.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.line,
    required this.note,
    required this.together,
    required this.showsDuties,
  });

  final String line;
  final String note;
  final Together together;
  final bool showsDuties;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: '받는 사람에게 보이는 모습',
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
              child: showsDuties ? const SampleTogether() : _daysOff(context),
            ),
            Divider(height: 1, thickness: 1, color: colors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 11, 16, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    line,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.3,
                      height: 1.45,
                    ),
                  ),
                  Text(
                    note,
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The days off of the two weeks from tomorrow on, as the server gives them.
  Widget _daysOff(BuildContext context) {
    final duty = DutyColors.of(context);
    final days = [
      for (var i = 1; i <= Together.daysAhead; i++)
        DutyRoster.dayAfter(together.today, i),
    ];
    final spans = <({DateTime from, DateTime to, bool isPartial})>[];
    for (final day in days) {
      final shared = together.mine.on(day);
      if (shared == null || !shared.type.isOff) continue;
      final last = spans.lastOrNull;
      if (last != null &&
          !last.isPartial &&
          !shared.isPartial &&
          DutyRoster.dayAfter(last.to) == day) {
        spans.last = (from: last.from, to: day, isPartial: false);
      } else {
        spans.add((from: day, to: day, isPartial: shared.isPartial));
      }
    }
    String weekday(DateTime day) => AppUtils.weekDay2Text(day.weekday);
    if (spans.isEmpty) {
      return const RecordNote('앞으로 2주 안에 적어 둔 쉬는 날이 없어요.', top: 0);
    }
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (:from, :to, :isPartial) in spans)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: duty.okSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              [
                if (from == to)
                  '${from.day}일 ${weekday(from)}'
                else
                  '${from.day}–${to.day}일 ${weekday(from)}–${weekday(to)}',
                if (isPartial) '오후부터',
              ].join(' '),
              style: TextStyle(
                color: duty.ok,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
      ],
    );
  }
}
