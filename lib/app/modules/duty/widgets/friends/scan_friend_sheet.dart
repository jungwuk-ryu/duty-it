import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/friends/friend.dart';
import 'package:duty_it/app/core/utils/app_link.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/records/record_parts.dart';
import 'package:duty_it/app/services/code_reader.dart';
import 'package:duty_it/app/services/friends/friend_service.dart';
import 'package:duty_it/app/widgets/code_camera.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';

/// Scans the code on a friend's screen, which makes us friends at once.
class ScanFriendSheet extends StatefulWidget {
  const ScanFriendSheet({
    super.key,
    required this.onBack,
    required this.onFriend,
    required this.onGathering,
    required this.onCode,
  });

  final VoidCallback onBack;

  /// Somebody is a friend now, by their name and their number as one.
  final void Function(String name, int id) onFriend;

  /// I am with others who are about to be friends all at once.
  final VoidCallback onGathering;

  /// Puts in the code instead.
  final VoidCallback onCode;

  @override
  State<ScanFriendSheet> createState() => _ScanFriendSheetState();
}

class _ScanFriendSheetState extends State<ScanFriendSheet> {
  final _service = Get.find<FriendService>();
  final _reader = CodeReader();

  /// Null while the camera is being asked for.
  CodeReading? _reading;
  bool _isBusy = false;

  /// What was wrong with the last code.
  String? _problem;

  /// The code last read, which stays before the camera for a while.
  String? _last;
  Timer? _forgetting;

  /// Who still has to say yes.
  String? _asked;

  static const _tryAgain = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _reader.onFound = _onFound;
    unawaited(_start());
  }

  Future<void> _start() async {
    final reading = await _reader.start();
    if (mounted) setState(() => _reading = reading);
  }

  @override
  void dispose() {
    _forgetting?.cancel();
    _reader.dispose();
    super.dispose();
  }

  void _onFound(String text) {
    if (!mounted || _isBusy || _asked != null || text == _last) return;
    _last = text;
    HapticFeedback.mediumImpact();
    final uri = Uri.tryParse(text);
    switch (uri == null ? null : AppLink.fromUri(uri)) {
      case InviteLink(:final token):
        unawaited(_befriend(token));
      case RoomLink(:final token):
        unawaited(_join(token));
      case _:
        _say('듀잇 친구의 QR이 아니에요');
    }
  }

  /// Says why nothing came of it. The same code is read once more in a while.
  void _say(String problem) {
    setState(() {
      _isBusy = false;
      _problem = problem;
    });
    _forgetting?.cancel();
    _forgetting = Timer(_tryAgain, () => _last = null);
  }

  void _sayWhy(RequestFail fail) => _say(
    fail.response?.statusCode == HttpStatus.notFound
        ? '시간이 지난 QR이에요. 친구 화면을 다시 열어 주세요'
        : fail.serverFail?.message ?? '연결하지 못했어요. 다시 비춰 주세요',
  );

  Future<void> _befriend(String token) async {
    setState(() => _isBusy = true);
    final opened = await _service.api.openLink(token);
    if (!mounted) return;
    if (opened is! RequestSuccess<FriendLinkPreview>) {
      return _sayWhy(opened as RequestFail);
    }
    if (opened.data.isMine) return _say('내 QR이에요. 친구의 QR을 비춰 주세요');
    final name = opened.data.ownerName;
    final before = {
      for (final friend in _service.book.value.friends) friend.id,
    };
    final accepted = await _service.acceptLink(token);
    if (!mounted) return;
    switch (accepted) {
      case RequestSuccess(data: final id?) when before.contains(id):
        _say('$name님과는 이미 친구예요');
      case RequestSuccess(data: final id?):
        widget.onFriend(name, id);
      case RequestSuccess():
        setState(() {
          _isBusy = false;
          _asked = name;
        });
      case RequestFail():
        _sayWhy(accepted);
    }
  }

  Future<void> _join(String token) async {
    setState(() => _isBusy = true);
    final result = await _service.room.join(token);
    if (!mounted) return;
    if (result is RequestFail) return _sayWhy(result);
    widget.onGathering();
  }

  @override
  Widget build(BuildContext context) {
    if (_asked case final name?) {
      return ConditionSheet(
        title: '친구 요청을 보냈어요',
        note: '$name님이 확인하면 친구가 돼요',
        applyLabel: '확인',
        onApply: Navigator.of(context).pop,
        children: const [SizedBox(height: 4)],
      );
    }
    final byCode = Center(
      child: DutyCardButton(
        icon: Icons.dialpad_rounded,
        label: '코드로 입력하기',
        onTap: widget.onCode,
      ),
    );
    final isOff =
        _reading == CodeReading.refused || _reading == CodeReading.missing;
    return ConditionSheet(
      onBack: widget.onBack,
      title: 'QR 찍기',
      note: isOff ? null : '친구 화면의 QR을 비춰 주세요',
      applyLabel: '설정에서 켜기',
      onApply: _reading == CodeReading.refused
          ? () => unawaited(openAppSettings())
          : null,
      children: [
        if (isOff)
          RecordNote(
            _reading == CodeReading.refused
                ? '카메라가 꺼져 있어요. 켜면 친구의 QR을 찍을 수 있어요.'
                : '이 기기에서는 카메라를 쓸 수 없어요.',
            top: 0,
          )
        else ...[
          CodeCamera(
            view: CodeReader.name,
            isOpen: _reading == CodeReading.on,
            isFound: _isBusy,
            height: 300,
          ),
          if (_problem case final problem?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  AppUtils.keepWords(problem),
                  semanticsLabel: problem,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                  ),
                ),
              ),
            ),
        ],
        const SizedBox(height: 14),
        byCode,
        const SizedBox(height: 12),
      ],
    );
  }
}
