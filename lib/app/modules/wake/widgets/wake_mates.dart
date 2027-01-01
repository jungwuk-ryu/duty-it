import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/while_shown.dart';
import 'package:duty_it/app/core/wake/wake_people.dart';
import 'package:duty_it/app/modules/assistant/widgets/pressable.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// How it stands with ringing somebody's phone once more.
enum _Nudge { isOnItsWay, isSent, hasFailed }

/// Those who get up for the same duty: whether they are up, and a way to have
/// a phone that nobody answers ring once more. There is nothing of it until
/// the server has told.
class WakeMates extends StatefulWidget {
  const WakeMates({super.key, required this.day, required this.line});

  /// The day the duty starts on, as `2026-12-28`.
  final String day;
  final WakeLine line;

  @override
  State<WakeMates> createState() => _WakeMatesState();
}

class _WakeMatesState extends State<WakeMates> {
  /// The server is not to be asked more often than that.
  static const _every = Duration(seconds: 30);

  /// However many ask for it, no phone rings again sooner.
  static const _rest = Duration(minutes: 1);

  late final WhileShown _looks;
  WakeApi? _api;
  bool _isLooking = false;
  List<WakeMate> _mates = const [];
  final _nudges = <WakePerson, _Nudge>{};
  final _rests = <Timer>[];

  @override
  void initState() {
    super.initState();
    _looks = WhileShown(_every, _look);
    unawaited(_look());
  }

  @override
  void dispose() {
    _looks.dispose();
    for (final rest in _rests) {
      rest.cancel();
    }
    super.dispose();
  }

  Future<void> _look() async {
    if (_isLooking) return;
    _isLooking = true;
    try {
      final api = _api ??= await widget.line();
      if (api == null || !mounted) return;
      final result = await api.mates(widget.day);
      if (!mounted) return;
      if (result case RequestSuccess(:final data)) {
        setState(() => _mates = data);
      }
    } finally {
      _isLooking = false;
    }
  }

  Future<void> _nudge(WakePerson person) async {
    unawaited(HapticFeedback.selectionClick());
    setState(() => _nudges[person] = _Nudge.isOnItsWay);
    final result = await _api!.nudge(widget.day, person);
    if (!mounted) return;
    switch (result) {
      case RequestSuccess():
        setState(() => _nudges[person] = _Nudge.isSent);
        _rests.add(Timer(_rest, () => setState(() => _nudges.remove(person))));
      case RequestFail(:final response)
          when const {404, 409}.contains(response?.statusCode):
        // They got up just now, or are no mate any more.
        setState(() => _nudges.remove(person));
        await _look();
      case RequestFail():
        setState(() => _nudges[person] = _Nudge.hasFailed);
    }
  }

  @override
  Widget build(BuildContext context) => _mates.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            label: '같이 일어나기',
            child: Column(
              children: [
                for (final mate in _mates)
                  _Mate(
                    key: ValueKey(mate.person),
                    mate: mate,
                    nudge: _nudges[mate.person],
                    onNudge: () => unawaited(_nudge(mate.person)),
                  ),
              ],
            ),
          ),
        );
}

class _Mate extends StatelessWidget {
  const _Mate({
    super.key,
    required this.mate,
    required this.nudge,
    required this.onNudge,
  });

  final WakeMate mate;
  final _Nudge? nudge;
  final VoidCallback onNudge;

  bool get _isAwake => mate.state == WakeMateState.awake;

  /// It says no more than that there is no answer: somebody may be up long
  /// since, without a line.
  String get _state => switch (mate.state) {
    WakeMateState.awake => switch (mate.awakeAt) {
      final at? => '${DutyWords.clockOf(at.seoulWallTime)}에 일어났어요',
      null => '일어났어요',
    },
    _ when nudge == _Nudge.isSent => '한 번 더 깨웠어요',
    _ when nudge == _Nudge.hasFailed => '못 보냈어요. 다시 눌러 주세요',
    WakeMateState.noAnswer => '아직 답이 없어요',
    WakeMateState.beforeAlarm => '아직 알람 전이에요',
  };

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.symmetric(vertical: 4),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: WakeColors.hairline, width: .5)),
    ),
    child: Row(
      spacing: 10,
      children: [
        FriendFace(name: mate.name, size: 34),
        Expanded(
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mate.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.3,
                    height: 1.3,
                  ),
                ),
                Semantics(
                  liveRegion: nudge != null,
                  child: Text(
                    AppUtils.keepWords(_state),
                    semanticsLabel: _state,
                    style: const TextStyle(
                      color: WakeColors.quiet,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_isAwake)
          const Padding(
            padding: EdgeInsets.only(right: 6),
            child: Icon(Icons.check_rounded, size: 20, color: WakeColors.awake),
          )
        else if (mate.canNudge && nudge != _Nudge.isSent)
          _NudgeButton(
            name: mate.name,
            onTap: nudge == _Nudge.isOnItsWay ? null : onNudge,
          ),
      ],
    ),
  );
}

class _NudgeButton extends StatelessWidget {
  const _NudgeButton({required this.name, required this.onTap});

  final String name;

  /// Null while it is on its way.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: '$name님 깨우기',
    excludeSemantics: true,
    onTap: onTap,
    child: Pressable(
      onTap: onTap,
      child: Opacity(
        opacity: onTap == null ? .5 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          decoration: BoxDecoration(
            color: WakeColors.track,
            borderRadius: BorderRadius.circular(15),
          ),
          child: const Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              '깨우기',
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -.3,
                height: 1.3,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
