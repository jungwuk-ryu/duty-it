import 'dart:async';

import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/hangul_search.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/leave_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:duty_it/app/modules/home/widgets/search_bar.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/services/friends/ward_keeper.dart';
import 'package:duty_it/app/services/friends/many_answers.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

/// Somebody who waits for an answer, and what there is to know of them.
typedef Asking = ({int id, String name, String? note});

/// Answers several who asked for the same, where a card each would push
/// everything else away. Nobody is picked before I say whom: a yes shows them
/// my roster.
class AnswerManySheet extends StatefulWidget {
  const AnswerManySheet._({
    required this.title,
    this.note,
    required this.read,
    required this.yes,
    required this.onYes,
    required this.onNo,
    required this.welcome,
    this.onMore,
  });

  /// Those who would like to be friends.
  static Future<void> showFriends(BuildContext context) {
    final service = Get.find<FriendService>();
    List<FriendRequest> received() => service.book.value.requests.received;
    List<FriendRequest> those(Set<int> ids) => [
      for (final request in received())
        if (ids.contains(request.id)) request,
    ];
    return ConditionSheet.show(
      context,
      (_) => AnswerManySheet._(
        title: '친구 요청',
        note: '서로 근무와 쉬는 날 공개',
        read: () => [
          (
            title: '요청한 사람',
            people: [
              for (final request in received())
                (
                  id: request.id,
                  name: request.name,
                  note: '${DutyWords.date(request.requestedAt)} 요청',
                ),
            ],
          ),
        ],
        yes: '친구 받기',
        onYes: (ids) => service.acceptRequests(those(ids)),
        onNo: (ids) => service.dropRequests(those(ids)),
        welcome: (who) => '$who과 친구가 됐어요',
        onMore: (context, id) =>
            LeaveFriendSheet.showFor(context, those({id}).single),
      ),
    );
  }

  /// Those who would like to come into the ward of [keeper], which I look
  /// after.
  static Future<void> showWard(BuildContext context, WardKeeper keeper) {
    final name = keeper.ward!.name;
    List<WardJoinRequest> those(Set<int> ids) => [
      for (final request in keeper.ward?.requests ?? const <WardJoinRequest>[])
        if (ids.contains(request.id)) request,
    ];
    return ConditionSheet.show(
      context,
      (_) => AnswerManySheet._(
        title: '$name 참여 요청',
        read: () {
          final ward = keeper.ward;
          List<Asking> asking(bool Function(WardJoinRequest request) test) => [
            for (final request in ward?.requests ?? const <WardJoinRequest>[])
              if (test(request))
                (
                  id: request.id,
                  name: request.name,
                  note: request.isInvited ? null : '초대 없이 찾아온 사람',
                ),
          ];
          // Without a roster nobody is in it, which says nothing of them.
          return ward == null || ward.months.isEmpty
              ? [(title: '요청한 사람', people: asking((_) => true))]
              : [
                  (
                    title: '근무표에 있는 이름',
                    people: asking((request) => request.isInRoster),
                  ),
                  (
                    title: '근무표에 없는 이름',
                    people: asking((request) => !request.isInRoster),
                  ),
                ];
        },
        yes: '들어오게 하기',
        onYes: (ids) => keeper.acceptAll(those(ids)),
        onNo: (ids) => keeper.declineAll(those(ids)),
        welcome: (who) => '$who이 $name에 들어왔어요',
      ),
    );
  }

  final String title;
  final String? note;

  /// Who waits now, in parts.
  final List<({String title, List<Asking> people})> Function() read;
  final String yes;
  final Future<ManyAnswers> Function(Set<int> ids) onYes;
  final Future<ManyAnswers> Function(Set<int> ids) onNo;

  /// What to say of those who came in.
  final String Function(String who) welcome;

  /// What else can be done about one of them.
  final Future<void> Function(BuildContext context, int id)? onMore;

  @override
  State<AnswerManySheet> createState() => _AnswerManySheetState();
}

class _AnswerManySheetState extends State<AnswerManySheet> {
  final _search = TextEditingController();
  final _picked = <int>{};
  bool _isBusy = false;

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

  List<Asking> get _all => [for (final part in widget.read()) ...part.people];

  /// There is nothing left to do here once all are answered.
  void _closeIfDone() {
    if (mounted && _all.isEmpty) Navigator.of(context).pop();
  }

  Future<void> _answer({required bool isYes}) async {
    final asked = [
      for (final person in _all)
        if (_picked.contains(person.id)) person,
    ];
    final ids = {for (final person in asked) person.id};
    setState(() {
      _isBusy = true;
      _picked.clear();
    });
    // They are gone from the list at once.
    final sending = isYes ? widget.onYes(ids) : widget.onNo(ids);
    _closeIfDone();
    final answers = await sending;
    if (mounted) setState(() => _isBusy = false);
    final name = asked.length == 1 ? '${asked.single.name}님' : null;
    AppUtils.showSnackBar(
      _resultOf(answers, name: name, isYes: isYes),
      duration: Duration(seconds: answers.left.isEmpty ? 2 : 4),
    );
  }

  String _resultOf(
    ManyAnswers answers, {
    required String? name,
    required bool isYes,
  }) {
    final done = answers.done;
    final left = answers.left.length;
    if (done == 0 && left == 0) return '그사이 거둔 요청이에요';
    final who = name ?? '$done명';
    return [
      if (done > 0) isYes ? widget.welcome(who) : '거절했어요. $who에게 알림은 가지 않아요',
      if (left > 0)
        answers.reason ??
            '${done > 0 ? '$left명에게는 ' : ''}답을 보내지 못했어요. 잠시 뒤 다시 해 주세요',
    ].join('. ');
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final all = _all;
    final query = _search.text.trim();
    final picked = _picked.intersection({for (final it in all) it.id});
    final lines = [
      for (final (:title, :people) in widget.read())
        ..._part(title, [
          for (final person in people)
            if (HangulSearch.finds(query, person.name)) person,
        ]),
    ];
    final count = picked.length;
    final canAnswer = count > 0 && !_isBusy;
    return ConditionSheet(
      title: widget.title,
      note: widget.note,
      footer: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TwoButtons(
          quiet: count == 0 ? '거절' : '$count명 거절',
          onQuiet: canAnswer ? () => unawaited(_answer(isYes: false)) : null,
          main: count == 0 ? widget.yes : '$count명 ${widget.yes}',
          onMain: canAnswer ? () => unawaited(_answer(isYes: true)) : null,
        ),
      ),
      rowCount: lines.length,
      rowBuilder: (_, index) => lines[index](),
      children: [
        if (all.length > _few)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: HomeSearchBar(
              controller: _search,
              hintText: '이름이나 초성으로 찾기',
              filled: true,
            ),
          ),
        if (lines.isEmpty)
          RecordNote(query.isEmpty ? '남은 요청 없음' : '‘$query’님을 못 찾았어요', top: 12),
      ],
    );
  });

  /// Built as it is scrolled to: it may be about hundreds.
  List<Widget Function()> _part(String title, List<Asking> people) => [
    if (people.isNotEmpty)
      () {
        final ids = [for (final person in people) person.id];
        final isAllPicked = _picked.containsAll(ids);
        return RowsHeading(
          title,
          count: people.length,
          isAllPicked: isAllPicked,
          onPickAll: people.length == 1
              ? null
              : () => setState(
                  () => isAllPicked
                      ? _picked.removeAll(ids)
                      : _picked.addAll(ids),
                ),
        );
      },
    for (final person in people) () => _row(person),
  ];

  Widget _row(Asking person) {
    final row = FriendRow(
      key: ValueKey(person.id),
      face: FriendFace(name: person.name),
      name: person.name,
      note: person.note,
      isChecked: _picked.contains(person.id),
      onTap: () => setState(
        () => _picked.contains(person.id)
            ? _picked.remove(person.id)
            : _picked.add(person.id),
      ),
    );
    final onMore = widget.onMore;
    return onMore == null
        ? row
        : Row(
            children: [
              Expanded(child: row),
              IconButton(
                tooltip: '${person.name}님 차단이나 신고',
                onPressed: () => unawaited(
                  onMore(context, person.id).then((_) => _closeIfDone()),
                ),
                icon: Icon(
                  Icons.more_horiz_rounded,
                  size: 22,
                  color: context.colors.icon,
                ),
              ),
            ],
          );
  }
}
