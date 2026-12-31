import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/friend_invite.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/modules/duty/controllers/duty_space_controller.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/code_ground.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_words.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/gathered_faces.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_code.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/way_in.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What those are to each other who start to work together.
const newColleagues = '입사 동기';

enum RoomEntrance {
  /// Has one friend come to me, by the digits I tell them.
  alone,

  /// Has others come to me.
  gather,

  /// Goes to somebody by the code they show.
  code,

  /// Goes on where I am already.
  stay,
}

/// Makes friends of everybody in one place: one shows a code, which the others
/// scan or put in.
///
/// Nobody is to know that the server calls this a room. It opens with the
/// sheet, and closes by itself unless somebody came.
class FriendRoomSheet extends StatefulWidget {
  const FriendRoomSheet({
    super.key,
    this.entrance = RoomEntrance.gather,
    this.token,
    this.group,
    this.name,
    this.above = const [],
    this.below = const [],
    this.onBack,
    this.onInvite,
  });

  /// Has others come to me: into [group], or into a new one, which is called
  /// [name] if it has one already. With the [token] of a link goes to whoever
  /// sent it.
  static Future<void> show(
    BuildContext context, {
    String? token,
    FriendGroup? group,
    String? name,
  }) => ConditionSheet.show(
    context,
    (_) => FriendRoomSheet(
      entrance: token == null ? RoomEntrance.gather : RoomEntrance.code,
      token: token,
      group: group,
      name: name,
    ),
  );

  final RoomEntrance entrance;
  final String? token;
  final FriendGroup? group;
  final String? name;

  /// What stands around my digits while nobody came.
  final List<Widget> above;
  final List<Widget> below;

  /// To the other ways to add a friend.
  final VoidCallback? onBack;

  /// What was put in is no digits but an invitation, by its token.
  final ValueChanged<String>? onInvite;

  @override
  State<FriendRoomSheet> createState() => _FriendRoomSheetState();
}

class _FriendRoomSheetState extends State<FriendRoomSheet> with SignInRefresh {
  final _service = Get.find<FriendService>();
  late final _visit = _service.room;
  final _code = TextEditingController();
  late RoomEntrance _entrance = widget.entrance;

  late final String _name =
      widget.group?.name ??
      widget.name ??
      FriendWords.gathering(Get.find<DutySpaceController>().readNow());

  /// Whether what is shown is the room I am in.
  late bool _isIn = _entrance == RoomEntrance.stay || _hasMine;

  /// I had others come already, and some did.
  bool get _hasMine {
    final room = _visit.room.value;
    return _isGathering &&
        room != null &&
        _visit.isOpen &&
        room.isHosting &&
        room.others.isNotEmpty &&
        room.name == _name;
  }

  /// Whom a code or a link leads to, before I say yes.
  FriendRoomPreview? _found;

  /// Why it does not go on.
  String? _problem;
  bool _isBusy = false;

  late final WhileShown _looking;

  /// What the person was about to do when the login came up.
  VoidCallback? _afterLogin;

  /// Often enough to see somebody come while they stand beside.
  static const _lookEvery = Duration(milliseconds: 2500);

  @override
  void initState() {
    super.initState();
    _code.addListener(_onCode);
    if (_service.isSignedIn.value) unawaited(_service.loadProfile());
    if (!_isIn && _service.isSignedIn.value && _isGathering) {
      _isBusy = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open());
    }
    if (widget.token case final token?) {
      _isBusy = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _find(() => _service.api.openRoomLink(token)),
      );
    }
    _looking = WhileShown(_lookEvery, () => unawaited(_look()));
  }

  bool get _isGathering => _entrance != RoomEntrance.code;

  @override
  void dispose() {
    _looking.dispose();
    _code.dispose();
    // Not while the tree is taken down, which others look at.
    scheduleMicrotask(() {
      unawaited(_visit.leaveEmpty());
      _dropPair();
    });
    super.dispose();
  }

  /// Two who met alone need no group for it.
  void _dropPair() {
    final room = _visit.room.value;
    if (room == null || !_isPair(room)) return;
    if (room.status != FriendRoomStatus.completed) return;
    _visit.leaveBehind();
    if (room.groupId case final id?) unawaited(_service.deleteGroup(id));
  }

  /// Whether the group has nobody but one new friend, and no name anybody
  /// gave it.
  bool _isPair(FriendRoom room) {
    if (widget.group != null || room.others.length != 1) return false;
    final group = _service.book.value.group(room.groupId ?? -1);
    return FriendWords.isUnnamed(group?.name ?? room.name) &&
        (group?.friendIds.length ?? 1) <= 1;
  }

  // ---------- Having others come ----------

  Future<void> _open() async {
    if (!mounted) return;
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    final result = await _visit.open(_name, groupId: widget.group?.id);
    if (!mounted) return _visit.leaveEmpty();
    setState(() {
      _isBusy = false;
      _isIn = result is RequestSuccess;
      if (result case RequestFail(:final serverFail)) {
        _problem = serverFail?.message ?? '연결하지 못했어요. 잠시 뒤 다시 해 주세요';
      }
    });
  }

  Future<void> _look() async {
    if (!_isIn || _isBusy) return;
    final count = _visit.room.value?.members.length ?? 0;
    await _visit.look();
    if (!mounted || _isBusy) return;
    final room = _visit.room.value;
    if (room == null) return;
    if (room.members.length > count) {
      unawaited(HapticFeedback.mediumImpact());
    }
    // A code is good for ten minutes. As long as nobody used it, the next one
    // takes its place without a word.
    if (_isStale(room)) unawaited(_open());
  }

  static bool _isStale(FriendRoom room) =>
      room.status == FriendRoomStatus.closed &&
      room.isHosting &&
      room.others.isEmpty;

  Future<void> _complete(FriendRoom room) async {
    setState(() => _isBusy = true);
    final seen = {for (final member in room.members) member.id};
    final result = await _visit.complete();
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (result is! RequestFail) {
      unawaited(HapticFeedback.mediumImpact());
      return;
    }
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

  // ---------- Going to somebody ----------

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
    // Only a link leads to somebody without an account.
    if (_hasCode && _service.isSignedIn.value) _findByCode();
  }

  bool get _hasCode => _code.text.length == 4;

  /// A message somebody sent, with whatever else is in it.
  void _onInvite(AppLink link) {
    if (!mounted) return;
    switch (link) {
      case InviteLink(:final token):
        widget.onInvite?.call(token);
      case RoomLink(:final token):
        _code.clear();
        unawaited(_find(() => _service.api.openRoomLink(token)));
      case _:
        break;
    }
  }

  static final _digits = RegExp(r'(?<!\d)\d{4}(?!\d)');

  Future<void> _paste() async {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    if (FriendInvite.findIn(text) case final link?) return _onInvite(link);
    if (_digits.firstMatch(text)?[0] case final code?) {
      _code.text = code;
      return;
    }
    AppUtils.showSnackBar('복사한 초대가 없어요. 카톡에서 메시지를 복사해 주세요');
  }

  void _findByCode() {
    final code = _code.text;
    unawaited(_find(() => _service.api.findRoom(code), code: code));
  }

  Future<void> _find(
    Future<RequestResult<FriendRoomPreview>> Function() ask, {
    String? code,
  }) async {
    if (!mounted) return;
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    final result = await ask();
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      // Another code may be there by now.
      if (code != null && code != _code.text) return;
      switch (result) {
        case RequestSuccess(:final data):
          _found = data;
          FocusManager.instance.primaryFocus?.unfocus();
        case RequestFail(:final response, :final serverFail):
          _problem = switch (response?.statusCode) {
            HttpStatus.notFound when code == null =>
              '시간이 지났어요. 친구에게 다시 불러 달라고 해 주세요',
            HttpStatus.notFound => '$code 코드가 없어요. 친구 화면을 다시 봐 주세요',
            HttpStatus.tooManyRequests => '여러 번 틀렸어요. 10분 뒤에 다시 해 주세요',
            _ => serverFail?.message ?? '연결하지 못했어요. 잠시 뒤 다시 해 주세요',
          };
      }
    });
  }

  void _join(FriendRoomPreview found) {
    if (!_hasAccount(() => _join(found))) return;
    unawaited(_goTo(found));
  }

  Future<void> _goTo(FriendRoomPreview found) async {
    setState(() => _isBusy = true);
    final result = await _visit.join(found.token);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _isIn = result is RequestSuccess;
    });
    switch (result) {
      case RequestSuccess():
        unawaited(HapticFeedback.mediumImpact());
      case RequestFail(:final serverFail):
        AppUtils.showSnackBar(
          serverFail?.message ?? '연결하지 못했어요. 친구 화면을 다시 확인해 주세요',
        );
    }
  }

  // ---------- The account ----------

  /// Whether there is an account. If not, the login comes up, after which
  /// [then] is gone on with.
  bool _hasAccount(VoidCallback then) {
    if (_service.isSignedIn.value) return true;
    _afterLogin = then;
    unawaited(Get.toNamed<void>(Routes.LOGIN));
    return false;
  }

  /// Goes on with what the login was for.
  @override
  void onSignedIn() {
    unawaited(_service.loadProfile());
    final then = _afterLogin;
    _afterLogin = null;
    then?.call();
  }

  /// Others see the account's nickname until there is a name for them.
  bool get _asksMyName => !(_service.profile.value?.isChosen ?? true);

  void _leave() {
    unawaited(_visit.leave());
    _goBack();
  }

  void _goBack() =>
      widget.onBack == null ? Navigator.of(context).pop() : widget.onBack!();

  void _showGroup(int? groupId) {
    Navigator.of(context).pop();
    unawaited(
      seeTogether(scope: groupId == null ? null : FriendScope.group(groupId)),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final room = _visit.room.value;
    final isSignedIn = _service.isSignedIn.value;
    final isAlone = _entrance == RoomEntrance.alone;
    if (!_isIn) {
      return isAlone
          ? _mine(null)
          : _isGathering
          ? _gathering(null, isSignedIn)
          : _coming(isSignedIn);
    }
    return switch (room?.status) {
      FriendRoomStatus.open when isAlone && room!.isHosting =>
        room.others.isEmpty ? _mine(room) : _came(room),
      FriendRoomStatus.open when !room!.isHosting => _waiting(room),
      FriendRoomStatus.open => _gathering(room, isSignedIn),
      FriendRoomStatus.completed => _done(room!),
      _ when room != null && _isStale(room) =>
        isAlone ? _mine(null) : _gathering(null, isSignedIn),
      _ => _over(room),
    };
  });

  /// [room] is null until there are digits.
  Widget _mine(FriendRoom? room) => ConditionSheet(
    title: '친구 추가',
    children: [
      ...widget.above,
      if (_problem case final problem?) ...[
        Semantics(liveRegion: true, child: RecordNote(problem, top: 0)),
        const SizedBox(height: 10),
        Center(
          child: DutyCardButton(
            icon: Icons.refresh_rounded,
            label: '다시 하기',
            onTap: () => unawaited(_open()),
          ),
        ),
      ] else
        MyCode.digits(
          digits: room?.code,
          me: _service.profile.value,
          note: '친구가 듀잇에서 ‘코드 입력’에 넣으면 돼요',
          until: room?.expiresAt,
        ),
      ...widget.below,
    ],
  );

  /// Digits are few enough to be put in by mistake, so I say who it is.
  Widget _came(FriendRoom room) {
    final others = room.others;
    final who = others.length == 1
        ? '${others.single.name}님'
        : '${others.length}명';
    return ConditionSheet(
      onBack: widget.onBack,
      title: '$who${KoreanParticle.subject(who)} 들어왔어요',
      note: '아는 친구가 맞으면 눌러 주세요',
      isBusy: _isBusy,
      applyLabel: '$who${KoreanParticle.and(who)} 친구 되기',
      onApply: () => unawaited(_complete(room)),
      children: [
        CodeGround(
          child: GatheredFaces(
            members: room.members,
            asksMyName: _asksMyName,
            onRemove: (member) => unawaited(_remove(member)),
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  /// [room] is null until there is a code.
  Widget _gathering(FriendRoom? room, bool isSignedIn) {
    final group = widget.group;
    final count = room?.others.length ?? 0;
    final canRetry = _problem != null;
    return ConditionSheet(
      onBack: widget.onBack,
      title: group != null
          ? '‘${group.name}’에 더 부르기'
          : widget.name == null
          ? '여럿이 한꺼번에'
          : '${widget.name} 모으기',
      note: '친구가 듀잇에서 찍거나 코드를 입력해요',
      isBusy: _isBusy,
      canApply: !isSignedIn || canRetry || count > 0,
      applyLabel: !isSignedIn
          ? '로그인하고 시작하기'
          : canRetry
          ? '다시 하기'
          : count > 0
          ? '$count명과 친구 되기'
          : '친구를 기다리고 있어요',
      onApply: !isSignedIn
          ? () => _hasAccount(() => unawaited(_open()))
          : canRetry
          ? () => unawaited(_open())
          : () => unawaited(_complete(room!)),
      children: [
        if (_problem case final problem?)
          Semantics(liveRegion: true, child: RecordNote(problem, top: 0))
        else if (isSignedIn)
          CodeGround(
            child: Column(
              children: [
                CodeDigits(room?.code),
                const SizedBox(height: 12),
                CodeCard(
                  child: CardQr(room?.url, label: '친구들이 찍을 QR', size: 140),
                ),
                if (room != null)
                  RecordNote(
                    '${DutyWords.clockOf(room.expiresAt)}까지 쓸 수 있어요',
                    top: 14,
                  ),
                const SizedBox(height: 20),
                GatheredFaces(
                  members: room?.members ?? const [],
                  isWaiting: true,
                  asksMyName: _asksMyName,
                  onRemove: (member) => unawaited(_remove(member)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _coming(bool isSignedIn) {
    final found = _found;
    final hasLink = widget.token != null;
    final host = found?.hostName;
    return ConditionSheet(
      onBack: widget.onBack,
      title: !hasLink
          ? '코드 입력'
          : host == null
          ? '친구 추가'
          : '$host님이 불렀어요',
      note: hasLink ? '친구가 되면 서로 근무와 쉬는 날이 보여요' : '친구 화면에 보이는 숫자 네 자리예요',
      isBusy: _isBusy,
      canApply: found != null || !isSignedIn && _hasCode,
      applyLabel: [
        if (!isSignedIn) '로그인하고',
        if (found == null)
          '친구 되기'
        else if (found.memberCount > 1)
          '${found.memberCount}명과 친구 되기'
        else
          '$host님과 친구 되기',
      ].join(' '),
      onApply: found != null
          ? () => _join(found)
          : () => _hasAccount(_findByCode),
      children: [
        if (!hasLink)
          CodeField(
            controller: _code,
            length: 4,
            hint: '0000',
            keyboardType: TextInputType.number,
            formatter: _DigitsOrInvite(_onInvite),
          ),
        if (_problem case final problem?)
          Semantics(
            liveRegion: true,
            child: RecordNote(problem, top: hasLink ? 0 : 10),
          ),
        if (found != null) ...[
          if (!hasLink) const SizedBox(height: 14),
          _Found(found),
        ] else if (!hasLink) ...[
          const SizedBox(height: 12),
          Center(
            child: DutyCardButton(
              icon: Icons.content_paste_rounded,
              label: '받은 메시지 붙여넣기',
              onTap: () => unawaited(_paste()),
            ),
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _waiting(FriendRoom room) {
    final host = room.host?.name ?? '친구';
    return ConditionSheet(
      onBack: widget.onBack,
      title: '$host님을 기다리고 있어요',
      note: '$host님이 ‘친구 되기’를 누르면 끝나요',
      footer: Align(
        alignment: Alignment.center,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: DutyCardButton(
            icon: Icons.close_rounded,
            label: '그만두기',
            onTap: _leave,
          ),
        ),
      ),
      children: [
        CodeGround(
          child: GatheredFaces(members: room.members, asksMyName: _asksMyName),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _done(FriendRoom room) {
    final book = _service.book.value;
    final group = book.group(room.groupId ?? -1);
    final isPair = _isPair(room);
    return FriendsMade(
      names: [for (final member in room.others) member.name],
      group: isPair ? null : group,
      friendIds: [...?group?.friendIds],
      onDone: () => _showGroup(isPair ? null : room.groupId),
      onMore: widget.onBack,
    );
  }

  Widget _over(FriendRoom? room) {
    final isMine = room?.isHosting ?? false;
    final hasLink = widget.token != null;
    return ConditionSheet(
      onBack: widget.onBack,
      title: isMine ? '10분이 지났어요' : '지금은 이어지지 않아요',
      note: isMine ? '친구가 한 번 더 들어와야 해요' : '친구에게 다시 불러 달라고 해 주세요',
      applyLabel: isMine
          ? '새 코드 받기'
          : hasLink
          ? '확인'
          : '코드 입력하기',
      onApply: () {
        _visit.leaveBehind();
        if (isMine) return unawaited(_open());
        if (hasLink) return Navigator.of(context).pop();
        setState(() {
          _entrance = RoomEntrance.code;
          _isIn = false;
          _found = null;
          _code.clear();
        });
      },
      children: const [SizedBox(height: 4)],
    );
  }
}

/// Whom the code leads to.
class _Found extends StatelessWidget {
  const _Found(this.room);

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
        name: room.hostName,
        note: room.memberCount > 1 ? '${room.memberCount}명이 모여 있어요' : null,
      ),
    ),
  );
}

/// Lets digits through, and keeps a message that was put in for [onInvite].
class _DigitsOrInvite extends TextInputFormatter {
  const _DigitsOrInvite(this.onInvite);

  final ValueChanged<AppLink> onInvite;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (FriendInvite.findIn(newValue.text) case final link?) {
      // Not while the field is changing.
      scheduleMicrotask(() => onInvite(link));
      return oldValue;
    }
    return FilteringTextInputFormatter.digitsOnly.formatEditUpdate(
      oldValue,
      newValue,
    );
  }
}
