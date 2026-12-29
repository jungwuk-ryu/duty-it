import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/core/wake/wake_candidate.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_clock.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/add_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/modules/wake/widgets/sheets/help_words.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_book.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/wake/wake_help.dart';
import 'package:duty_it/app/services/wake/wake_keeper.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/empty_state_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Who is to call when an alarm stays without an answer. Somebody hears of it
/// only once the button is pressed: a tap in the list may be a slip.
class WakeHelperSheet extends StatefulWidget {
  const WakeHelperSheet({super.key});

  /// The name of whoever was asked, null where nobody was.
  static Future<String?> show(BuildContext context) {
    final help = WakeHelp.current;
    if (help == null) return Future.value();
    unawaited(help.refreshIfOld());
    unawaited(FriendService.current?.refreshIfOld());
    return ConditionSheet.show<String>(context, (_) => const WakeHelperSheet());
  }

  @override
  State<WakeHelperSheet> createState() => _WakeHelperSheetState();
}

class _WakeHelperSheetState extends State<WakeHelperSheet> {
  final _help = WakeHelp.current!;
  final _search = TextEditingController();

  /// What was picked in place of what holds. Nobody can be picked as well.
  ({WakeCandidate? who})? _pick;
  bool _showsAll = false;
  bool _isBusy = false;

  static const _title = '깨워 줄 사람';
  static const _note = '알람에 10분 동안 답이 없을 때만 부탁해요';

  /// The first ones are there for a reason. The others can be looked for.
  static const _first = 6;

  /// So many can be looked over without searching.
  static const _few = 12;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _send(WakeCandidate? who) async {
    setState(() => _isBusy = true);
    final failure = who == null
        ? await _help.drop()
        : await _help.ask(who.person);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (failure == null) {
      unawaited(HapticFeedback.mediumImpact());
      Navigator.of(context).pop(who?.name);
      return;
    }
    AppUtils.showSnackBar(
      who == null
          ? '바꾸지 못했어요. 잠시 뒤 다시 해 주세요'
          : HelpWords.failed(failure, who.name),
    );
  }

  @override
  Widget build(BuildContext context) => DutyClock(
    builder: (context, now) => Obx(() {
      if (!_help.isSignedIn.value) return _signedOut();
      final friends = FriendService.current;
      final book = friends?.book.value ?? const FriendBook();
      final ward = friends?.ward.mine.value?.ward;
      final rosters = friends?.ward.rosters.value ?? const {};
      final alarm = WakeKeeper.current?.plan.value.nextMorning(now);
      final all = WakeCandidate.among(
        today: AppUtils.calendarDay(now),
        alarm: alarm,
        friends: book.friends,
        rosters: book.rosters,
        groups: book.groups,
        ward: ward,
        wardPeople: [
          if (alarm != null)
            ...?rosters[DateTime.utc(alarm.day.year, alarm.day.month)]?.people,
        ],
      );
      final helper = _help.helper.value;
      if (all.isEmpty && helper == null) {
        return _nobodyYet(
          isBehind:
              book.at == null && (friends?.isBehind.value ?? true) ||
              _help.at.value == null && _help.isBehind.value,
          isKnown: book.at != null && _help.at.value != null,
        );
      }
      return _choices(all, helper, isKnown: _help.at.value != null);
    }),
  );

  Widget _choices(
    List<WakeCandidate> all,
    WakeHelper? helper, {
    required bool isKnown,
  }) {
    final people = [
      if (helper != null)
        WakeCandidate(
          name: helper.name,
          person: helper.person,
          fit: WakeFit.unknown,
          note: HelpWords.stateOf(helper.state),
        ),
      for (final it in all)
        if (helper == null || !it.person.isSameAs(helper.person)) it,
    ];
    // One more fits in the place of the button that would show it.
    final isShort = !_showsAll && people.length > _first + 1;
    final query = _showsAll ? _search.text : '';
    final shown = [
      for (final it in isShort ? people.take(_first) : people)
        if (HangulSearch.finds(query, it.name)) it,
    ];
    final pick = _pick;
    final who = pick?.who;
    bool isPicked(WakeCandidate it) => pick == null
        ? helper != null && it.person.isSameAs(helper.person)
        : who != null && it.person.isSameAs(who.person);
    final isNew = switch (pick) {
      null => false,
      (who: null) => helper != null,
      (:final who?) => helper == null || !who.person.isSameAs(helper.person),
    };
    final foot = [
      if (isShort)
        Center(
          child: TextButton(
            onPressed: () => setState(() => _showsAll = true),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.secondaryText,
              minimumSize: const Size(48, 48),
            ),
            child: Text('${people.length}명 모두 보기'),
          ),
        ),
      FriendRow(
        face: const FriendFace.icon(Icons.block_rounded),
        name: '정하지 않기',
        note: '폰이 꺼지면 알릴 곳이 없어요',
        isExclusive: true,
        isChecked: pick == null ? isKnown && helper == null : who == null,
        onTap: () => setState(() => _pick = (who: null)),
      ),
      const RecordNote(
        '상대가 받아야 켜져요. ‘아직 답이 없어요’라는 알림만 가고, 근무나 위치는 가지 '
        '않아요. 내 전화번호도 가지 않으니 서로 번호를 아는 사람이 좋아요.',
        top: 14,
      ),
    ];
    return ConditionSheet(
      title: _title,
      note: _note,
      isBusy: _isBusy,
      canApply: isNew && isKnown,
      applyLabel: isNew && who == null ? '그만 부탁하기' : '부탁 보내기',
      onApply: () => unawaited(_send(who)),
      rowCount: shown.length + foot.length,
      rowBuilder: (context, index) {
        if (index >= shown.length) return foot[index - shown.length];
        final it = shown[index];
        return FriendRow(
          key: ValueKey(it.person),
          face: FriendFace(name: it.name),
          name: it.name,
          note: it.note,
          isExclusive: true,
          isChecked: isPicked(it),
          onTap: () => setState(() => _pick = (who: it)),
        );
      },
      children: [
        if (_showsAll && people.length > _few)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: HomeSearchBar(
              controller: _search,
              hintText: '이름이나 초성으로 찾기',
              filled: true,
            ),
          ),
        if (shown.isEmpty) RecordNote('‘$query’님을 못 찾았어요', top: 12),
      ],
    );
  }

  /// Why it takes an account, before anybody is asked for one.
  Widget _signedOut() => ConditionSheet(
    title: _title,
    note: _note,
    applyLabel: '로그인하고 고르기',
    onApply: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
    children: const [
      EmptyStateMessage(
        icon: Icons.call_outlined,
        title: '폰이 꺼져 있어도 전화로 깨워 줘요',
        message: '부탁을 주고받는 일이라 계정이 있어야 해요. 알람은 로그인 없이도 그대로 울려요.',
        padding: EdgeInsets.fromLTRB(12, 20, 12, 24),
      ),
    ],
  );

  Widget _nobodyYet({required bool isBehind, required bool isKnown}) =>
      ConditionSheet(
        title: _title,
        note: _note,
        children: [
          if (isBehind)
            EmptyStateMessage(
              icon: Icons.cloud_off_rounded,
              title: '친구를 불러오지 못했어요',
              message: '연결을 확인하고 다시 시도해 주세요.',
              actionLabel: '다시 시도',
              onAction: () {
                unawaited(_help.refresh());
                unawaited(FriendService.current?.refresh());
              },
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 24),
            )
          else if (!isKnown)
            const SizedBox(
              height: 180,
              child: Center(child: CircularProgressIndicator.adaptive()),
            )
          else
            EmptyStateMessage(
              icon: Icons.group_add_outlined,
              title: '부탁할 사람이 아직 없어요',
              message: '친구나 같은 병동 사람에게 부탁할 수 있어요.',
              actionLabel: '친구 추가하기',
              onAction: () => unawaited(AddFriendSheet.show(context)),
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 24),
            ),
        ],
      );
}
