import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/code_ground.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_room_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_row.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friends_made.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/my_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/received_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/scan_friend_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/send_link_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/stacks_for_text.dart';
import 'package:duty_it/app/modules/settings/widgets/settings_tiles.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/code_reader.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/line_icon.dart';
import 'package:duty_it/app/widgets/qr_view.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// The ways to add a friend.
enum AddFriendWay {
  /// They scan my code, which is in front from the start.
  mine,

  /// I scan theirs.
  scan,

  /// I put in the digits on their screen, or the message they sent.
  code,

  /// I found somebody by such a message.
  received,

  /// Several come together at once.
  gather,

  /// Goes on with those I am together with already.
  gathering,

  /// They are somewhere else.
  message,
}

/// Adds a friend. My code is in front for somebody who stands beside me, with
/// every other way right under it.
class AddFriendSheet extends StatefulWidget {
  const AddFriendSheet({super.key, this.way = AddFriendWay.mine});

  static Future<void> show(
    BuildContext context, {
    AddFriendWay way = AddFriendWay.mine,
  }) => ConditionSheet.show(context, (_) => AddFriendSheet(way: way));

  final AddFriendWay way;

  @override
  State<AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<AddFriendSheet> with SignInRefresh {
  final _service = Get.find<FriendService>();
  late final WhileShown _looking;
  late AddFriendWay _way = widget.way;

  /// Whoever is a friend and not among them scanned my code just now.
  late Set<int> _before = _friendIds;

  /// The one whose code I scanned.
  (String, int)? _made;

  /// The invitation I put in.
  String? _token;

  Set<int> get _friendIds => {
    for (final friend in _service.book.value.friends) friend.id,
  };

  /// Soon enough for two who wait for it together.
  static const _lookEvery = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _prepare();
    unawaited(_service.room.look());
    _looking = WhileShown(_lookEvery, _look);
  }

  void _prepare() {
    if (!_service.isSignedIn.value) return;
    unawaited(_service.loadProfile());
    unawaited(_service.links.renewCode());
  }

  @override
  void onSignedIn() {
    _before = _friendIds;
    _prepare();
  }

  bool _isLooking = false;

  /// Keeps the code fresh, and sees who scanned it.
  Future<void> _look() async {
    if (_isLooking || !_service.isSignedIn.value) return;
    if (_way != AddFriendWay.mine && _way != AddFriendWay.scan) return;
    _isLooking = true;
    await _service.links.renewCode();
    final count = _service.book.value.friends.length;
    await _service.lookForNew();
    if (_service.book.value.friends.length > count) {
      unawaited(HapticFeedback.mediumImpact());
    }
    _isLooking = false;
  }

  @override
  void dispose() {
    _looking.dispose();
    super.dispose();
  }

  void _go(AddFriendWay way) => setState(() => _way = way);

  /// Everybody so far was told of already.
  void _startOver() => setState(() {
    _before = _friendIds;
    _made = null;
    _way = AddFriendWay.mine;
  });

  void _seeTogether() {
    Navigator.of(context).pop();
    unawaited(seeTogether());
  }

  @override
  Widget build(BuildContext context) => switch (_way) {
    AddFriendWay.mine => Obx(() => _madeNow() ?? _mine()),
    AddFriendWay.scan => Obx(
      () =>
          _madeNow() ??
          ScanFriendSheet(
            onBack: _startOver,
            onCode: () => _go(AddFriendWay.code),
            onGathering: () => _go(AddFriendWay.gathering),
            onFriend: (name, id) => setState(() => _made = (name, id)),
          ),
    ),
    // Each has its own state, however alike they are.
    AddFriendWay.code ||
    AddFriendWay.gather ||
    AddFriendWay.gathering => FriendRoomSheet(
      key: ValueKey(_way),
      entrance: switch (_way) {
        AddFriendWay.code => RoomEntrance.code,
        AddFriendWay.gather => RoomEntrance.gather,
        _ => RoomEntrance.stay,
      },
      onBack: _startOver,
      onInvite: (token) => setState(() {
        _token = token;
        _way = AddFriendWay.received;
      }),
    ),
    AddFriendWay.received => ReceivedLinkSheet(
      token: _token!,
      onBack: () => _go(AddFriendWay.code),
    ),
    AddFriendWay.message => SendLinkSheet(onBack: _startOver),
  };

  /// Null while nobody has become a friend here.
  Widget? _madeNow() {
    final came = [
      for (final friend in _service.book.value.friends)
        if (!_before.contains(friend.id)) (friend.name, friend.id),
    ];
    final made = came.isEmpty ? [?_made] : came;
    if (made.isEmpty) return null;
    return FriendsMade(
      names: [for (final (name, _) in made) name],
      friendIds: [for (final (_, id) in made) id],
      onDone: _seeTogether,
      onMore: _startOver,
    );
  }

  Widget _mine() {
    if (!_service.isSignedIn.value) {
      return ConditionSheet(
        title: '친구 추가',
        note: '로그인하면 내 QR이 나와요',
        applyLabel: '로그인',
        onApply: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
        children: const [SizedBox(height: 4)],
      );
    }
    final links = _service.links;
    final hasLinks = links.isOpen.value;
    final code = links.code.value;
    final scans = CodeReader.isOffered;
    final room = _service.room.room.value;
    return ConditionSheet(
      title: '친구 추가',
      note: scans ? '내 QR을 보여 주거나 친구의 QR을 찍어요' : '친구에게 이 QR을 보여 주세요',
      children: [
        _MyCode(
          url: code?.url,
          me: _service.profile.value,
          // Only a page on the web lets the phone's own camera lead here.
          note: hasLinks
              ? '친구가 카메라로 비추면 바로 친구가 돼요'
              : '친구가 듀잇에서 ‘QR 찍기’로 비추면 친구가 돼요',
          until: code?.instantUntil,
        ),
        const SizedBox(height: 10),
        if (room != null && _isTogether(room)) ...[
          SettingsCard(
            child: SettingsTile(
              icon: Icons.group_outlined,
              title: room.isHosting
                  ? '친구 ${room.others.length}명이 들어와 있어요'
                  : '${room.host?.name ?? '친구'}님을 기다리고 있어요',
              trailing: const SettingsChevron(),
              onTap: () => _go(AddFriendWay.gathering),
            ),
          ),
          const SizedBox(height: 10),
        ],
        _Ways([
          if (scans) (LineIcons.scan, 'QR 찍기', () => _go(AddFriendWay.scan)),
          (LineIcons.keys, '코드 입력', () => _go(AddFriendWay.code)),
          (LineIcons.message, '카톡·문자 초대', () => _go(AddFriendWay.message)),
          (LineIcons.people, '여럿이 한꺼번에', () => _go(AddFriendWay.gather)),
        ]),
        _Colleagues(_service),
        const SizedBox(height: 14),
        Text(
          AppUtils.keepWords('친구에게는 근무와 쉬는 날만 보여요'),
          semanticsLabel: '친구에게는 근무와 쉬는 날만 보여요',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.colors.muted,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }

  /// Whether somebody is in it with me. One of mine nobody came to is no
  /// matter.
  static bool _isTogether(FriendRoom room) =>
      room.status == FriendRoomStatus.open && room.others.isNotEmpty;
}

/// What a friend beside me scans, with the name they are going to see.
class _MyCode extends StatelessWidget {
  const _MyCode({
    required this.url,
    required this.me,
    required this.note,
    required this.until,
  });

  /// Null while there is none to scan.
  final String? url;
  final MyProfile? me;
  final String note;

  /// How long it is good for, by Korea's clock.
  final DateTime? until;

  static const _size = 172.0;

  @override
  Widget build(BuildContext context) {
    final note = url == null ? 'QR을 준비하고 있어요' : this.note;
    return CodeGround(
      hasDuties: true,
      child: Column(
        children: [
          CodeCard(
            url: url,
            label: '내 친구 추가 QR',
            size: _size,
            foot: _Name(me, width: _size),
          ),
          const SizedBox(height: 18),
          Text(
            AppUtils.keepWords(note),
            semanticsLabel: note,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.text,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            until == null || url == null
                ? ''
                : '${DutyWords.clockOf(until!)}까지 쓸 수 있어요',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.colors.secondaryText,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              fontFeatures: const [FontFeature.tabularFigures()],
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name(this.me, {required this.width});

  final MyProfile? me;
  final double width;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '친구에게 보이는 이름${me == null ? '' : ' ${me!.name}'}, 바꾸기',
    excludeSemantics: true,
    child: InkWell(
      onTap: () => unawaited(MyNameSheet.show(context)),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: width,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            Flexible(
              child: Text(
                me?.name ?? '내 이름',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: QrPainter.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                  height: 1.4,
                ),
              ),
            ),
            // Until they say it, friends see the account's nickname.
            if (me?.isChosen ?? true)
              const Icon(Icons.edit_rounded, size: 14, color: AppColors.g04)
            else
              const Text(
                '바꾸기',
                style: TextStyle(
                  color: AppColors.main,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  height: 1.4,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// What else there is to do, side by side as far as the names fit.
class _Ways extends StatelessWidget {
  const _Ways(this.ways);

  final List<(Path, String, VoidCallback)> ways;

  @override
  Widget build(BuildContext context) {
    final columns = stacksForText(context)
        ? 1
        : ways.length == 4
        ? 2
        : ways.length;
    return Column(
      spacing: 8,
      children: [
        for (var i = 0; i < ways.length; i += columns)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                for (final (icon, label, onTap) in ways.skip(i).take(columns))
                  Expanded(child: _Way(icon, label, onTap)),
              ],
            ),
          ),
      ],
    );
  }
}

class _Way extends StatelessWidget {
  const _Way(this.icon, this.label, this.onTap);

  final Path icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: colors.text,
        backgroundColor: colors.mutedSurface,
        minimumSize: const Size(0, 78),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        textStyle: const TextStyle(
          // A button's own style replaces the theme's font.
          fontFamily: FontFamily.pretendard,
          fontSize: 14,
          fontWeight: FontWeight.w700,
          letterSpacing: -.4,
          height: 1.35,
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 7,
        children: [
          LineIcon(icon, color: colors.text, width: 1.9),
          Text(
            AppUtils.keepWords(label),
            semanticsLabel: label,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Those of my ward who are no friends of mine yet.
class _Colleagues extends StatefulWidget {
  const _Colleagues(this.service);

  final FriendService service;

  @override
  State<_Colleagues> createState() => _ColleaguesState();
}

class _ColleaguesState extends State<_Colleagues> {
  /// Whom something is being sent to.
  int? _busyId;
  bool _showsAll = false;

  /// A ward may have more than one looks through here.
  static const _few = 4;

  Future<void> _change(WardMember member) async {
    if (_busyId != null) return;
    setState(() => _busyId = member.id);
    final isAsked = member.friendRequestId != null;
    final result = isAsked
        ? await widget.service.takeBackFrom(member)
        : await widget.service.askColleague(member);
    if (!mounted) return;
    setState(() => _busyId = null);
    if (result case RequestFail(:final serverFail)) {
      AppUtils.showSnackBar(
        serverFail?.message ??
            (isAsked
                ? '요청을 거두지 못했어요. 잠시 뒤 다시 해 주세요'
                : '친구 요청을 보내지 못했어요. 잠시 뒤 다시 해 주세요'),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final ward = widget.service.ward.ward;
    final members = [
      ...?ward?.others.where((member) => member.friendId == null),
    ];
    if (ward == null || members.isEmpty) return const SizedBox.shrink();
    final shown = _showsAll ? members : members.take(_few).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        RowsHeading('${ward.name}에서 듀잇을 쓰는 동료'),
        for (final member in shown)
          FriendRow(
            key: ValueKey(member.id),
            face: FriendFace(name: member.name),
            name: member.name,
            note: member.friendRequestId == null ? null : '수락을 기다리고 있어요',
            onTap: () => unawaited(_change(member)),
            hint: member.friendRequestId == null ? '친구 추가' : '요청 취소',
            trailing: _Ask(
              isAsked: member.friendRequestId != null,
              isBusy: _busyId == member.id,
            ),
          ),
        if (members.length > shown.length)
          TextButton(
            onPressed: () => setState(() => _showsAll = true),
            style: TextButton.styleFrom(
              foregroundColor: context.colors.secondaryText,
              minimumSize: const Size(0, 44),
              textStyle: const TextStyle(
                fontFamily: FontFamily.pretendard,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Text('${members.length - shown.length}명 더 보기'),
          ),
      ],
    );
  });
}

/// What tapping the row does, as a small button in it.
class _Ask extends StatelessWidget {
  const _Ask({required this.isAsked, required this.isBusy});

  final bool isAsked;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedOpacity(
      opacity: isBusy ? .4 : 1,
      duration: const Duration(milliseconds: 140),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isAsked ? colors.mutedSurface : colors.text,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          isAsked ? '요청 취소' : '추가',
          style: TextStyle(
            color: isAsked ? colors.secondaryText : colors.surface,
            fontSize: 14,
            fontWeight: FontWeight.w700,
            height: 1.3,
          ),
        ),
      ),
    );
  }
}
