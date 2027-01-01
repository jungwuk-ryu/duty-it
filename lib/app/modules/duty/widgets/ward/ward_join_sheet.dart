import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/ward.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/models/friend_scope.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/see_together.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/time_together_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/way_in.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_head.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_name_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_settings_sheet.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_visibility_field.dart';
import 'package:duty_it/app/modules/duty/widgets/ward/ward_words.dart';
import 'package:duty_it/app/routes/app_pages.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/icon_tile.dart';
import 'package:duty_it/app/widgets/sign_in_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// Comes into a ward somebody called me to: which one it is, whether its
/// rosters have me, and from when on it sees mine.
class WardJoinSheet extends StatefulWidget {
  const WardJoinSheet({super.key, this.token});

  /// With the [token] of a link, or without one by the code somebody gave me.
  static Future<void> show(BuildContext context, {String? token}) =>
      ConditionSheet.show(context, (_) => WardJoinSheet(token: token));

  final String? token;

  @override
  State<WardJoinSheet> createState() => _WardJoinSheetState();
}

class _WardJoinSheetState extends State<WardJoinSheet> with SignInRefresh {
  final _service = Get.find<FriendService>();
  late final _keeper = _service.ward;
  final _code = TextEditingController();
  final _name = TextEditingController();

  /// Where the code or the link leads.
  WardPreview? _ward;

  /// Why it leads nowhere.
  String? _problem;

  /// The invitation is gone for good, rather than out of reach.
  bool _isClosed = false;

  /// What the rosters have under a name, by that name.
  final _found = <String, WardNameFound>{};

  /// Why the name could not be looked up, or I not come in with it.
  String? _nameProblem;
  WardVisibility _visibility = WardVisibility.joinedMonth;
  bool _isBusy = false;

  /// Whoever looks after the ward has to let me in.
  WardApplication? _application;

  @override
  void initState() {
    super.initState();
    _code.addListener(_onCode);
    _name.addListener(_onName);
    if (widget.token != null) unawaited(_open());
    unawaited(_fillInName());
  }

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Friends know me by a name I chose, most likely the one in the roster.
  Future<void> _fillInName() async {
    await _service.loadProfile();
    final profile = _service.profile.value;
    if (!mounted || _name.text.isNotEmpty) return;
    if (profile != null && profile.isChosen) _name.text = profile.name;
  }

  void _onName() => setState(() => _nameProblem = null);

  // ---------- Which ward ----------

  String _lastCode = '';

  /// Six letters are looked up without another tap.
  void _onCode() {
    final code = _code.text;
    if (code == _lastCode) return;
    _lastCode = code;
    setState(() => _problem = null);
    if (code.length == WardInvite.codeLength) unawaited(_findCode());
  }

  Future<void> _findCode() {
    final code = _code.text;
    return _find(() => _service.api.ward.find(code), code: code);
  }

  Future<void> _open() => _find(() => _service.api.ward.open(widget.token!));

  Future<void> _find(
    Future<RequestResult<WardPreview>> Function() ask, {
    String? code,
  }) async {
    setState(() => _isBusy = true);
    final result = await ask();
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      // Another code may be there by now.
      if (code != null && code != _code.text) return;
      switch (result) {
        case RequestSuccess(:final data):
          _ward = data;
          FocusManager.instance.primaryFocus?.unfocus();
        case RequestFail(:final response):
          _isClosed = response?.statusCode == HttpStatus.notFound;
          _problem = switch (response?.statusCode) {
            HttpStatus.notFound => '이 코드로 열린 병동이 없어요. 한 번 더 확인해 주세요',
            HttpStatus.tooManyRequests => '코드를 여러 번 틀렸어요. 10분 뒤에 다시 넣어 주세요',
            _ => '병동을 찾지 못했어요. 연결을 확인하고 다시 해 주세요',
          };
      }
    });
  }

  // ---------- Coming in ----------

  /// Looks for me in the rosters. Only when asked to: whoever tries too many
  /// names has to wait.
  Future<void> _findName(WardPreview ward, String name) async {
    setState(() => _isBusy = true);
    final result = await _service.api.ward.findName(ward.token, name);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      switch (result) {
        case RequestSuccess(:final data):
          _found[name] = data;
          FocusManager.instance.primaryFocus?.unfocus();
        case final RequestFail fail:
          _refused(fail, '이름을 찾지 못했어요. 잠시 뒤 다시 해 주세요');
      }
    });
  }

  Future<void> _join(WardPreview ward, String name) async {
    setState(() => _isBusy = true);
    final result = await _keeper.join(
      ward,
      name: name,
      visibility: _visibility,
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      switch (result) {
        case RequestSuccess(:final data):
          HapticFeedback.mediumImpact();
          _application = data.application;
          if (data.ward != null) _enter('${ward.name}에 들어왔어요');
        case final RequestFail fail:
          _refused(fail, '들어가지 못했어요. 잠시 뒤 다시 해 주세요');
      }
    });
  }

  void _refused(RequestFail fail, String otherwise) {
    if (fail.response?.statusCode == HttpStatus.notFound) {
      // It was closed while I was at it.
      _ward = null;
      _isClosed = true;
      _problem = '초대가 닫혔어요. 새 코드를 받아 주세요';
      _code.clear();
    } else {
      _nameProblem = WardWords.problem(fail, otherwise);
    }
  }

  void _enter([String? done]) {
    Navigator.of(context).pop();
    if (done != null) AppUtils.showSnackBar(done);
    unawaited(seeTogether(scope: FriendScope.ward));
  }

  /// Goes on with what the login was for: the ward may turn out to be mine.
  @override
  void onSignedIn() {
    unawaited(_fillInName());
    switch (_ward) {
      case null:
        break;
      case _ when widget.token != null:
        unawaited(_open());
      case _:
        unawaited(_findCode());
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final isSignedIn = _service.isSignedIn.value;
    final current = _keeper.ward;
    return switch ((_application, _ward)) {
      (final application?, _) => _asked(application),
      (null, final ward?) when ward.isMine => _mine(ward),
      (null, final ward?) when !isSignedIn => _signIn(ward),
      (null, final ward?) when current != null => _elsewhere(ward, current),
      (null, final ward?) => _invited(ward),
      _ => widget.token == null ? _byCode() : _byLink(),
    };
  });

  static const _face = IconTile(WardHead.icon);

  Widget _byCode() => ConditionSheet(
    title: '초대 코드로 들어가기',
    note: '병동에서 받은 여섯 글자를 넣어요',
    isBusy: _isBusy,
    canApply: _code.text.length == WardInvite.codeLength,
    applyLabel: '병동 찾기',
    onApply: () => unawaited(_findCode()),
    children: [
      CodeField(
        controller: _code,
        length: WardInvite.codeLength,
        hint: '724K9P',
        // Has no letters but Latin ones, and the digits beside them.
        keyboardType: TextInputType.visiblePassword,
        textCapitalization: TextCapitalization.characters,
        formatter: TextInputFormatter.withFunction((_, next) {
          final code = WardInvite.codeIn(next.text);
          return code == next.text
              ? next
              : TextEditingValue(
                  text: code,
                  selection: TextSelection.collapsed(offset: code.length),
                );
        }),
      ),
      if (_problem case final problem?)
        Semantics(liveRegion: true, child: RecordNote(problem)),
      const SizedBox(height: 8),
    ],
  );

  Widget _byLink() => _problem == null
      ? const ConditionSheet(
          title: '병동 초대',
          note: '어느 병동인지 보고 있어요',
          applyLabel: '들어가기',
          isBusy: true,
          onApply: _nothing,
          children: [SizedBox(height: 4)],
        )
      : ConditionSheet(
          title: _isClosed ? '닫혔거나 없는 초대예요' : '초대를 열지 못했어요',
          note: _isClosed
              ? '초대는 7일 동안 열려 있어요. 새로 보내 달라고 해 주세요'
              : '연결을 확인하고 다시 해 주세요',
          applyLabel: _isClosed ? '확인' : '다시 열기',
          onApply: _isClosed
              ? () => Navigator.of(context).pop()
              : () {
                  _problem = null;
                  unawaited(_open());
                },
          children: const [SizedBox(height: 4)],
        );

  static void _nothing() {}

  static String _aboutOf(WardPreview ward) =>
      '${ward.hospital} · ${ward.memberCount}명이 함께 보고 있어요';

  Widget _mine(WardPreview ward) => ConditionSheet(
    leading: _face,
    title: '이미 들어와 있는 병동이에요',
    note: '${ward.hospital} ${ward.name}',
    applyLabel: '보러 가기',
    onApply: _enter,
    children: const [SizedBox(height: 4)],
  );

  Widget _signIn(WardPreview ward) => ConditionSheet(
    leading: _face,
    title: '${ward.name}에 초대받았어요',
    note: _aboutOf(ward),
    applyLabel: '로그인하고 들어가기',
    onApply: () => unawaited(Get.toNamed<void>(Routes.LOGIN)),
    children: const [
      RecordNote(
        '병동 근무표를 받고 내 근무를 누구에게 보일지는 계정으로 정해요. '
        '달력에 적어 둔 근무는 로그인해도 그대로예요.',
        top: 0,
      ),
      SizedBox(height: 4),
    ],
  );

  /// Nobody is in two wards at once.
  Widget _elsewhere(WardPreview ward, Ward current) => ConditionSheet(
    leading: _face,
    title: '${ward.name}에 초대받았어요',
    note: _aboutOf(ward),
    footer: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: DutyCardButton(
          icon: Icons.tune_rounded,
          label: '${current.name} 설정 보기',
          onTap: () => unawaited(WardSettingsSheet.show(context)),
        ),
      ),
    ),
    children: [
      RecordNote(
        '지금은 ${current.name}에 들어가 있어요. 병동은 한 곳만 들어갈 수 있어서, '
        '옮기려면 먼저 그 병동에서 나와야 해요.',
        top: 0,
      ),
      const SizedBox(height: 4),
    ],
  );

  Widget _invited(WardPreview ward) {
    final name = _name.text.trim();
    final found = _found[name];
    return ConditionSheet(
      leading: _face,
      title: '${ward.name}에 초대받았어요',
      note: _aboutOf(ward),
      isBusy: _isBusy,
      canApply: name.isNotEmpty && !(found?.isTaken ?? false),
      applyLabel: found == null ? '근무표에서 내 이름 찾기' : '들어가기',
      onApply: () =>
          unawaited(found == null ? _findName(ward, name) : _join(ward, name)),
      children: [
        WardNameField(_name),
        if (_nameProblem case final problem?)
          Semantics(liveRegion: true, child: RecordNote(problem)),
        if (found != null) ...[
          const SizedBox(height: 10),
          Semantics(liveRegion: true, child: _InRoster(name, found)),
          if (!found.isTaken) ...[
            WardVisibilityField(
              selected: _visibility,
              onSelected: (visibility) =>
                  setState(() => _visibility = visibility),
            ),
          ],
        ],
        const RecordNote(
          '병동에서는 이름과 근무만 보여요. 약속, 메모, 급여는 아무에게도 안 보여요.',
          top: 14,
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _asked(WardApplication application) => ConditionSheet(
    leading: _face,
    title: switch (application.ownerName) {
      final name? => '$name님이 확인하고 있어요',
      null => '병동에서 확인하고 있어요',
    },
    note: '${application.name}에 들어가고 싶다고 알렸어요',
    applyLabel: '확인',
    onApply: () => Navigator.of(context).pop(),
    children: const [
      RecordNote('앱을 닫아도 돼요. 확인되면 알림으로 알려드려요.', top: 0),
      SizedBox(height: 4),
    ],
  );
}

/// What the rosters of the ward have for [name].
class _InRoster extends StatelessWidget {
  const _InRoster(this.name, this.found);

  final String name;
  final WardNameFound found;

  @override
  Widget build(BuildContext context) {
    if (found.isTaken) {
      return RecordNote(
        '이미 ‘$name’ 이름으로 들어온 사람이 있어요. 근무표에 적힌 그대로인지 확인해 주세요.',
        top: 0,
      );
    }
    if (!found.isFound) {
      return TimeTogetherCard(
        title: '근무표에 아직 ‘$name’ 이름이 없어요',
        note: '그대로 들어가면 다음 근무표부터 이 이름을 찾아요.',
        isFound: false,
      );
    }
    final months = [for (final month in found.months) month.month.month];
    return TimeTogetherCard(
      title: '근무표에서 $name님을 찾았어요',
      note: found.days == 0
          ? '들어가면 내 달력에 이어져요.'
          : '${months.join(', ')}월 근무 ${found.days}칸이 있어요. '
                '내 달력의 비어 있는 날에 채워져요.',
    );
  }
}
