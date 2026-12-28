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
import 'package:duty_it/app/modules/duty/widgets/labeled_field.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/app_segmented_control.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Makes friends of everybody in one place: one opens a room and calls out its
/// number, and the others put it in.
class FriendRoomSheet extends StatefulWidget {
  const FriendRoomSheet({
    super.key,
    this.joins = false,
    this.token,
    this.group,
  });

  /// Goes on in the room I am in, or starts with opening one, with putting in
  /// a number when it [joins], or with the room behind [token]. A room for
  /// [group] calls more people into it.
  static Future<void> show(
    BuildContext context, {
    bool joins = false,
    String? token,
    FriendGroup? group,
  }) {
    // What the last one came to was told already.
    final visit = Get.find<FriendService>().room;
    if (!visit.isOpen) visit.leaveBehind();
    return ConditionSheet.show(
      context,
      (_) => FriendRoomSheet(joins: joins, token: token, group: group),
    );
  }

  final bool joins;
  final String? token;
  final FriendGroup? group;

  @override
  State<FriendRoomSheet> createState() => _FriendRoomSheetState();
}

class _FriendRoomSheetState extends State<FriendRoomSheet> with SignInRefresh {
  final _space = Get.find<DutySpaceController>();
  final _service = Get.find<FriendService>();
  late final _visit = _service.room;
  late final _roomName = TextEditingController(
    text: widget.group?.name ?? '${DutyWords.date(_space.readNow())} 모임',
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

  /// The person was about to go in when the login came up.
  FriendRoomPreview? _entering;

  /// What people who become friends all at once mostly are to each other.
  static const _usualNames = ['입사 동기', '우리 병동', '학교 친구'];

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
    if (code.length == 4) {
      unawaited(_find(() => _service.api.findRoom(code), code: code));
    }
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

  void _open() => unawaited(
    _enter(
      () => _visit.open(_roomName.text.trim(), groupId: widget.group?.id),
      '방을 열지 못했어요. 잠시 뒤 다시 해 주세요',
    ),
  );

  void _join(FriendRoomPreview found) {
    // A link gets people here who have no account yet.
    if (!_service.isSignedIn.value) {
      _entering = found;
      unawaited(Get.toNamed<void>(Routes.LOGIN));
      return;
    }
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
    final entering = _entering;
    _entering = null;
    if (!mounted || entering == null) return;
    if (_service.profile.value?.isChosen ?? false) _join(entering);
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
    if (groupId != null) {
      _space.friends.open(FriendScope.group(groupId));
    }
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
          ? found != null && isNamed
          : _roomName.text.trim().isNotEmpty && isNamed,
      applyLabel: !_joins
          ? '방 열기'
          : isSignedIn
          ? '들어가기'
          : '로그인하고 들어가기',
      onApply: _joins ? () => found == null ? null : _join(found) : _open,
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
          if (widget.token == null) _CodeField(_code),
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
        if (room.isHosting) _WayIn(room),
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

/// The four digits, large enough to read while somebody calls them out.
class _CodeField extends StatelessWidget {
  const _CodeField(this.controller);

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textAlign: TextAlign.center,
      maxLength: 4,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: TextStyle(
        color: colors.text,
        fontSize: 34,
        fontWeight: FontWeight.w800,
        letterSpacing: 14,
        fontFeatures: const [FontFeature.tabularFigures()],
        height: 1.3,
      ),
      decoration: dutyFieldDecoration(context, hint: '0000').copyWith(
        counterText: '',
        labelText: null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
      ),
    );
  }
}

/// How others get into my room: the number to be called out, or a code to
/// scan for those who stand close.
class _WayIn extends StatefulWidget {
  const _WayIn(this.room);

  final FriendRoom room;

  @override
  State<_WayIn> createState() => _WayInState();
}

class _WayInState extends State<_WayIn> {
  bool _isThere = false;
  bool _showsCode = false;

  @override
  void initState() {
    super.initState();
    unawaited(_look());
  }

  Future<void> _look() async {
    final isThere = await Get.find<FriendService>().links.leads(
      widget.room.url,
    );
    if (mounted) setState(() => _isThere = isThere);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final number = _BigCode(widget.room.code);
    if (!_isThere) return number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showsCode)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            decoration: BoxDecoration(
              color: colors.mutedSurface,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                QrView(widget.room.url, label: '방에 들어오는 QR'),
                const SizedBox(height: 10),
                Text(
                  '휴대폰 카메라로 비추면 들어와요',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.secondaryText,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          )
        else
          number,
        const SizedBox(height: 8),
        Center(
          child: DutyCardButton(
            icon: _showsCode ? Icons.dialpad_rounded : Icons.qr_code_2_rounded,
            label: _showsCode ? '번호로 보기' : 'QR로 보기',
            onTap: () => setState(() => _showsCode = !_showsCode),
          ),
        ),
      ],
    );
  }
}

/// The number of an open room, to be called out.
class _BigCode extends StatelessWidget {
  const _BigCode(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      container: true,
      label: '방 번호 ${code.split('').join(' ')}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: colors.mutedSurface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            Text(
              '방 번호',
              style: TextStyle(
                color: colors.secondaryText,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
            ),
            FittedBox(
              child: Text(
                code,
                style: TextStyle(
                  color: colors.text,
                  fontSize: 52,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 12,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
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
