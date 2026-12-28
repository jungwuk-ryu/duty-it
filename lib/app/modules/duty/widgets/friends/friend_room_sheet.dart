import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/way_in.dart';
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What those are to each other who start to work together.
const newColleagues = '입사 동기';

/// Makes friends of everybody in one place: one opens a room and calls out its
/// number, and the others put it in.
class FriendRoomSheet extends StatefulWidget {
  const FriendRoomSheet({
    super.key,
    this.joins = false,
    this.token,
    this.group,
    this.name,
  });

  /// Goes on in the room I am in, or starts with opening one, with putting in
  /// a number when it [joins], or with the room behind [token]. A room for
  /// [group] calls more people into it. Any other is called [name] unless I
  /// change that.
  static Future<void> show(
    BuildContext context, {
    bool joins = false,
    String? token,
    FriendGroup? group,
    String? name,
  }) {
    // What the last one came to was told already.
    final visit = Get.find<FriendService>().room;
    if (!visit.isOpen) visit.leaveBehind();
    return ConditionSheet.show(
      context,
      (_) =>
          FriendRoomSheet(joins: joins, token: token, group: group, name: name),
    );
  }

  final bool joins;
  final String? token;
  final FriendGroup? group;
  final String? name;

  @override
  State<FriendRoomSheet> createState() => _FriendRoomSheetState();
}

class _FriendRoomSheetState extends State<FriendRoomSheet> with SignInRefresh {
  final _space = Get.find<DutySpaceController>();
  final _service = Get.find<FriendService>();
  late final _visit = _service.room;
  late final _roomName = TextEditingController(
    text:
        widget.group?.name ??
        widget.name ??
        '${DutyWords.date(_space.readNow())} 모임',
  );
  final _code = TextEditingController();
  final _myName = MyNameEditor();
  late bool _joins = widget.joins || widget.token != null;

  /// The room a number or a link leads to, before going in.
  FriendRoomPreview? _found;

  /// Why there is none.
  String? _problem;
  bool _isBusy = false;

  /// I was in a room that is gone now.
  bool _wasIn = false;

  late final WhileShown _looking;

  /// What the person was about to do when the login came up.
  VoidCallback? _afterLogin;

  /// What people who become friends all at once mostly are to each other.
  static const _usualNames = [newColleagues, '우리 병동', '학교 친구'];

  /// Often enough to see somebody come in while they stand beside.
  static const _lookEvery = Duration(milliseconds: 2500);

  @override
  void initState() {
    super.initState();
    for (final field in [_roomName, _code, _myName]) {
      field.addListener(_changed);
    }
    _code.addListener(_onCode);
    unawaited(_myName.load());
    if (widget.token case final token? when !_visit.isOpen) {
      unawaited(_find(() => _service.api.openRoomLink(token)));
    }
    _looking = WhileShown(_lookEvery, _visit.look);
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _looking.dispose();
    _roomName.dispose();
    _code.dispose();
    _myName.dispose();
    super.dispose();
  }

  // ---------- Going in ----------

  String _lastCode = '';

  /// Four digits are looked up without another tap.
  void _onCode() {
    final code = _code.text;
    if (code == _lastCode) return;
    _lastCode = code;
    setState(() {
      _found = null;
      _problem = null;
    });
    // Only a link leads to a room without an account.
    if (_hasCode && _service.isSignedIn.value) _findByCode();
  }

  bool get _hasCode => _code.text.length == 4;

  void _findByCode() {
    final code = _code.text;
    unawaited(_find(() => _service.api.findRoom(code), code: code));
  }

  Future<void> _find(
    Future<RequestResult<FriendRoomPreview>> Function() ask, {
    String? code,
  }) async {
    setState(() => _isBusy = true);
    final result = await ask();
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      // Another number may be there by now.
      if (code != null && code != _code.text) return;
      switch (result) {
        case RequestSuccess(:final data):
          _found = data;
          FocusManager.instance.primaryFocus?.unfocus();
        case RequestFail(:final response, :final serverFail):
          _problem = switch (response?.statusCode) {
            HttpStatus.notFound when code == null =>
              '방이 닫혔어요. 방을 연 사람에게 번호를 물어봐 주세요',
            HttpStatus.notFound => '$code번 방이 없어요. 번호를 다시 확인해 주세요',
            HttpStatus.tooManyRequests => '번호를 여러 번 틀렸어요. 10분 뒤에 다시 넣어 주세요',
            _ => serverFail?.message ?? '방을 찾지 못했어요. 잠시 뒤 다시 해 주세요',
          };
      }
    });
  }

  /// Settles the name the others are about to see, then goes on to [then].
  Future<void> _enter(
    Future<RequestResult<FriendRoom>> Function() then,
    String failure,
  ) async {
    setState(() => _isBusy = true);
    final result = await _myName.save() ? await then() : null;
    if (!mounted) return;
    setState(() => _isBusy = false);
    switch (result) {
      case RequestSuccess():
        HapticFeedback.mediumImpact();
        setState(() => _wasIn = true);
      case RequestFail(:final serverFail):
        AppUtils.showSnackBar(serverFail?.message ?? failure);
      case null:
        break;
    }
  }

  /// Whether there is an account. If not, the login comes up, after which
  /// [then] is gone on with.
  bool _hasAccount(VoidCallback then) {
    if (_service.isSignedIn.value) return true;
    _afterLogin = then;
    unawaited(Get.toNamed<void>(Routes.LOGIN));
    return false;
  }

  void _open() {
    if (!_hasAccount(_open)) return;
    unawaited(
      _enter(
        () => _visit.open(_roomName.text.trim(), groupId: widget.group?.id),
        '방을 열지 못했어요. 잠시 뒤 다시 해 주세요',
      ),
    );
  }

  void _join(FriendRoomPreview found) {
    if (!_hasAccount(() => _join(found))) return;
    unawaited(
      _enter(() => _visit.join(found.token), '방에 들어가지 못했어요. 번호를 다시 확인해 주세요'),
    );
  }

  /// Goes on with what the login was for. Somebody new says first what others
  /// are to call them.
  @override
  void onSignedIn() => unawaited(_goOn());

  Future<void> _goOn() async {
    await _myName.load();
    final then = _afterLogin;
    _afterLogin = null;
    if (!mounted || then == null) return;
    // To look for a room takes no name yet.
    final isLooking = _joins && _found == null;
    if (isLooking || (_service.profile.value?.isChosen ?? false)) then();
  }

  // ---------- Inside ----------

  Future<void> _complete(FriendRoom room) async {
    setState(() => _isBusy = true);
    final seen = {for (final member in room.members) member.id};
    final result = await _visit.complete();
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result is! RequestFail) return;
    final came = [
      for (final member in _visit.room.value?.members ?? <FriendRoomMember>[])
        if (!seen.contains(member.id)) member.name,
    ];
    AppUtils.showSnackBar(
      came.isEmpty
          ? '친구가 되지 못했어요. 잠시 뒤 다시 해 주세요'
          : '${came.first}님이 막 들어왔어요. 확인하고 다시 눌러 주세요',
    );
  }

  Future<void> _remove(FriendRoomMember member) async {
    final result = await _visit.remove(member);
    if (result is RequestFail) {
      AppUtils.showSnackBar('내보내지 못했어요. 잠시 뒤 다시 해 주세요');
    }
  }

  void _leave() {
    unawaited(_visit.leave());
    Navigator.of(context).pop();
  }

  void _showGroup(int? groupId) {
    Navigator.of(context).pop();
    unawaited(
      seeTogether(scope: groupId == null ? null : FriendScope.group(groupId)),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final room = _visit.room.value;
    return switch (room?.status) {
      FriendRoomStatus.open => _inside(room!),
      FriendRoomStatus.completed => _done(room!),
      FriendRoomStatus.closed => _closed(room),
      null => _wasIn ? _closed(null) : _start(),
    };
  });

  Widget _start() {
    final isSignedIn = _service.isSignedIn.value;
    // Until then the account's nickname is what others see.
    final asksName = isSignedIn && !(_service.profile.value?.isChosen ?? false);
    final isNamed = !isSignedIn || _myName.text.trim().isNotEmpty;
    final found = _found;
    final group = widget.group;
    return ConditionSheet(
      title: group == null ? '여럿이 한꺼번에' : '‘${group.name}’에 더 부르기',
      note: _joins ? '옆 사람이 불러준 숫자 네 자리를 넣어요' : '번호만 불러주면 모두 서로 친구가 돼요',
      isBusy: _isBusy,
      canApply: _joins
          ? isNamed && (found != null || !isSignedIn && _hasCode)
          : _roomName.text.trim().isNotEmpty && isNamed,
      applyLabel: [
        if (!isSignedIn) '로그인하고',
        _joins ? '들어가기' : '방 열기',
      ].join(' '),
      onApply: !_joins
          ? _open
          : found != null
          ? () => _join(found)
          : () => _hasAccount(_findByCode),
      children: [
        if (widget.token == null && group == null) ...[
          AppSegmentedControl<bool>(
            segments: const [
              AppSegment(value: false, label: '방 열기'),
              AppSegment(value: true, label: '번호 넣기'),
            ],
            selected: _joins,
            onSelected: (joins) => setState(() => _joins = joins),
          ),
          const SizedBox(height: 18),
        ],
        if (_joins) ...[
          if (widget.token == null)
            CodeField(
              controller: _code,
              length: 4,
              hint: '0000',
              keyboardType: TextInputType.number,
              formatter: FilteringTextInputFormatter.digitsOnly,
            ),
          if (_problem case final problem?)
            Semantics(
              liveRegion: true,
              child: RecordNote(problem, top: widget.token == null ? 10 : 0),
            ),
          if (found != null) ...[const SizedBox(height: 14), _FoundRoom(found)],
        ] else ...[
          LabeledField(
            label: '방 이름',
            child: DutyTextField(
              label: '방 이름',
              controller: _roomName,
              maxLength: FriendGroup.maxNameLength,
              hint: '예: 입사 동기',
            ),
          ),
          if (group == null)
            Wrap(
              spacing: 6,
              children: [
                for (final name in _usualNames)
                  IntrinsicWidth(
                    child: CategoryTag(
                      compact: true,
                      name: name,
                      isSelected: _roomName.text == name,
                      onTap: () => _roomName.text = name,
                    ),
                  ),
              ],
            ),
        ],
        if (asksName && (!_joins || found != null)) ...[
          const SizedBox(height: 16),
          MyNameField(_myName),
        ],
        RecordNote(
          _joins
              ? '방에 있는 사람들과 근무와 쉬는 날이 서로 보여요. 10분이 지난 번호는 열리지 않아요.'
              : '들어온 사람끼리 근무와 쉬는 날이 서로 보여요. 사람마다 나중에 바꿀 수 있어요. '
                    '방 이름은 저마다 그룹으로 남아요.',
          top: 14,
        ),
      ],
    );
  }

  Widget _inside(FriendRoom room) {
    final others = room.members.length - 1;
    final host = room.members.where((member) => member.isHost).firstOrNull;
    return ConditionSheet(
      title: room.name,
      note: room.isHosting
          ? '${DutyWords.clockOf(room.expiresAt)}까지 열려 있어요'
          : '${host?.name ?? '방을 연 사람'}님이 누르면 모두 친구가 돼요',
      isBusy: _isBusy,
      canApply: others > 0,
      applyLabel: others > 0 ? '$others명과 친구 되기' : '들어오길 기다리고 있어요',
      onApply: room.isHosting ? () => unawaited(_complete(room)) : null,
      footer: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DutyCardButton(
          icon: Icons.logout_rounded,
          label: room.isHosting ? '방 닫기' : '방에서 나가기',
          onTap: _leave,
        ),
      ),
      children: [
        if (room.isHosting)
          WayIn(
            code: BigCode(label: '방 번호', code: room.code),
            codeLabel: '번호로 보기',
            url: room.url,
            qrLabel: '방에 들어오는 QR',
          ),
        Semantics(
          liveRegion: true,
          child: RowsHeading('들어온 사람', count: room.members.length),
        ),
        for (final member in room.members)
          FriendRow(
            face: member.isMe
                ? const FriendFace.me()
                : FriendFace(name: member.name),
            name: member.isMe ? '${member.name} (나)' : member.name,
            note: member.isHost ? '방을 열었어요' : null,
            trailing: room.isHosting && !member.isMe
                ? _RemoveButton(member, onTap: () => unawaited(_remove(member)))
                : null,
          ),
        if (others == 0) RecordNote('들어온 사람이 여기에 바로 나와요.'),
      ],
    );
  }

  Widget _done(FriendRoom room) {
    final names = [
      for (final member in room.members)
        if (!member.isMe) member.name,
    ];
    return FriendsMade(
      names: names,
      group: room.name,
      friendIds: [...?_service.book.value.group(room.groupId ?? -1)?.friendIds],
      onDone: () => _showGroup(room.groupId),
    );
  }

  Widget _closed(FriendRoom? room) => ConditionSheet(
    title: '방이 닫혔어요',
    note: room?.isHosting ?? false
        ? '열고 10분이 지났어요'
        : '10분이 지났거나, 방을 연 사람이 닫았어요',
    applyLabel: '처음부터 다시 하기',
    onApply: () {
      _visit.leaveBehind();
      setState(() {
        _wasIn = false;
        _found = null;
        _code.clear();
      });
    },
    children: const [SizedBox(height: 4)],
  );
}

class _FoundRoom extends StatelessWidget {
  const _FoundRoom(this.room);

  final FriendRoomPreview room;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: FriendRow(
        face: FriendFace(name: room.hostName),
        name: '‘${room.name}’ 방',
        note: '${room.hostName}님이 열었어요 · ${room.memberCount}명',
      ),
    ),
  );
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton(this.member, {required this.onTap});

  final FriendRoomMember member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: '${member.name}님 내보내기',
    onPressed: onTap,
    icon: Icon(Icons.close_rounded, size: 20, color: context.colors.icon),
  );
}
