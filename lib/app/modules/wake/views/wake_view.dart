import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/wake/wake_call.dart';
import 'package:duty_it/app/core/wake/wake_room.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/mission_words.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_head.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_mates.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_mission_card.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_room_view.dart';
import 'package:duty_it/app/services/wake/wake_api.dart';
import 'package:duty_it/app/services/wake/wake_phone.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The page of a ringing alarm, from its first ring until it is off: a window
/// at that hour, the time, and one thing to do. It needs nothing of the app,
/// which may be locked away behind it.
class WakeView extends StatelessWidget {
  const WakeView({
    super.key,
    required this.session,
    required this.phone,
    required this.onClose,
    this.onOpenRoster,
    this.line,
  });

  /// Has a call for as long as this is shown.
  final WakeSession session;
  final WakePhone phone;
  final VoidCallback onClose;

  /// Null where the roster is not to be opened from here.
  final VoidCallback? onOpenRoster;

  /// Asks who else is up, once it is off. Null where nobody is asked.
  final WakeLine? line;

  /// The light is that of the hour it rings at, and stays so.
  static WakeLight _lightOf(WakeCall call) => call.page.kind == WakePageKind.nap
      ? WakeLight.dusk
      : WakeLight.at(call.rings.first.seoulWallTime);

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: AppTheme.overlayStyle(Brightness.dark),
    child: Theme(
      data: AppTheme.dark,
      child: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          final call = session.call;
          if (call == null) {
            return const ColoredBox(color: WakeRoomView.ground);
          }
          return PopScope(
            // It would only hide what goes on ringing.
            canPop:
                session.isRehearsal ||
                session.step == WakeStep.waiting ||
                session.step == WakeStep.done,
            child: Material(
              color: WakeRoomView.ground,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ExcludeSemantics(
                    child: WakeRoomView(
                      light: _lightOf(call),
                      progress: session.progress,
                      snows: const {
                        12,
                        1,
                        2,
                      }.contains(call.rings.first.seoulWallTime.month),
                    ),
                  ),
                  _Page(
                    head: _head(call),
                    card: WakeFrame(
                      child: _FadesIn(
                        key: ValueKey((call.key, session.step)),
                        child: _card(call),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );

  static String _clock(DateTime instant) =>
      DutyWords.clockOf(instant.seoulWallTime);

  Widget _head(WakeCall call) {
    final day = call.page.day ?? session.now.toUtc().seoulWallTime;
    final isOver = session.step == WakeStep.done;
    return WakeHead(
      label: switch (session.step) {
        WakeStep.ring when call.page.kind == WakePageKind.question =>
          '한 번 더 확인해요',
        WakeStep.ring => '${call.title} · ${DutyWords.dateWithWeekday(day)}',
        WakeStep.waiting when session.next != null =>
          '${_clock(session.next!)}에 다시',
        WakeStep.mission when session.isLoud =>
          '${call.title} · ${DutyWords.dateWithWeekday(day)}',
        WakeStep.mission when !session.isRehearsal =>
          '${call.title} · 소리는 줄였어요',
        WakeStep.done => switch (call.page.kind) {
          _ when session.hasQuit => call.title,
          WakePageKind.wake || WakePageKind.question => '좋은 아침이에요',
          WakePageKind.nap => '잘 잤어요',
          WakePageKind.afterNight => '푹 잤어요',
          WakePageKind.trial => call.title,
        },
        _ => call.title,
      },
      now: () => session.now.toUtc().seoulWallTime,
      line: switch (call.page.kind) {
        WakePageKind.question => call.page.times,
        WakePageKind.trial when isOver => '',
        _ => call.text,
      },
      isSounding: switch (session.step) {
        WakeStep.ring => session.isSounding,
        WakeStep.mission => session.isLoud,
        _ => false,
      },
    );
  }

  Widget _card(WakeCall call) => switch (session.step) {
    WakeStep.ring => _ring(call),
    WakeStep.waiting => _waiting(call),
    WakeStep.mission => WakeMissionCard(
      session: session,
      phone: phone,
      aside: _quitAside,
    ),
    WakeStep.quitting => _quitting(),
    WakeStep.done => _done(call),
  };

  Widget get _quitAside => WakeAsides(
    children: [WakeAside(label: '그냥 끄기', onTap: session.askToQuit)],
  );

  Widget _missionButton(WakeCall call) {
    final mission = session.mission!;
    return WakeButton(
      label: WakeCall.taskFor(mission, call.page.thing),
      icon: mission.icon,
      onTap: session.begin,
    );
  }

  Widget _ring(WakeCall call) {
    final page = call.page;
    final snooze = [
      if (session.next case final next?)
        WakeAside(
          label: '${next.difference(session.ringsAt!).inMinutes}분만 더',
          time: _clock(next),
          onTap: session.snooze,
        ),
    ];
    if (session.mission case final mission?) {
      return WakeCard(
        title: mission.promiseWith(page.thing),
        note: page.why,
        children: [
          _missionButton(call),
          WakeAsides(
            children: [
              ...snooze,
              WakeAside(label: '그냥 끄기', onTap: session.askToQuit),
            ],
          ),
        ],
      );
    }
    if (page.kind == WakePageKind.trial) {
      return WakeCard(
        title: '잘 들리나요?',
        children: [
          WakeButton(label: '잘 들려요', onTap: session.turnOff),
          WakeAsides(
            children: [
              WakeAside(
                label: '안 들려요',
                onTap: () => session.turnOff(quits: true),
              ),
            ],
          ),
        ],
      );
    }
    if (page.kind == WakePageKind.question) {
      return WakeCard(
        title: '일어나 있나요?',
        note: '한 번만 눌러 주세요',
        children: [WakeButton(label: '일어났어요', onTap: session.turnOff)],
      );
    }
    final next = session.next;
    return WakeCard(
      title: page.kind == WakePageKind.nap ? '낮잠 끝, 나이트 가는 날이에요' : '일어날 시간이에요',
      note: switch (page.leavesAt) {
        final leaves? when page.kind == WakePageKind.nap =>
          '씻고 ${DutyWords.clockOf(leaves)}에 나가면 돼요',
        _ when next != null => '예비 알람은 ${_clock(next)}에 있어요',
        _ => '이번이 마지막 알람이에요',
      },
      children: [
        WakeButton(label: '끄기', onTap: session.turnOff),
        WakeAsides(children: snooze),
      ],
    );
  }

  Widget _waiting(WakeCall call) {
    final next = session.next;
    final hasMission = session.mission != null;
    return WakeCard(
      title: session.hasSnoozed ? '조금만 더 쉬어요' : '소리만 멈췄어요',
      note: next == null
          ? null
          : '${_clock(next)}에 다시 울려요.${session.isNextLast ? ' 그다음은 없어요.' : ''}',
      children: [
        if (hasMission)
          _missionButton(call)
        else
          WakeButton(label: '지금 일어나기', onTap: session.turnOff),
        if (hasMission) _quitAside,
      ],
    );
  }

  Widget _quitting() {
    final left = session.left;
    return WakeCard(
      title: '미션 없이 끌까요?',
      note: left.isEmpty
          ? '이제 다시 울리지 않아요.'
          : '예비 알람 ${left.map(_clock).join(', ')}도 같이 꺼져요.',
      children: [
        WakeButton(label: '계속 깨워 주세요', onTap: session.begin),
        WakeAsides(
          children: [
            WakeAside(
              label: '그냥 끄기',
              onTap: () => session.turnOff(quits: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _done(WakeCall call) {
    final page = call.page;
    if (page.kind == WakePageKind.trial) {
      return WakeCard(
        title: session.hasQuit ? '소리를 키워 주세요' : '잘 울렸어요',
        note: !session.hasQuit
            ? '알람이 떴고, 끈 것도 기록했어요.'
            // The buttons of an iPhone turn up music, unless told otherwise.
            : defaultTargetPlatform == TargetPlatform.iOS
            ? '폰 설정의 ‘사운드 및 햅틱’에서 벨소리를 키운 뒤에 다시 울려 보세요.'
            : '폰 옆 버튼으로 알람 소리를 키운 뒤에 다시 울려 보세요.',
        children: [WakeButton(label: '점검으로 돌아가기', onTap: onClose)],
      );
    }
    final hadBackups = session.left.isNotEmpty;
    final openRoster = onOpenRoster;
    return WakeCard(
      title: session.hasQuit
          ? '알람을 껐어요'
          : page.kind == WakePageKind.question
          ? '이제 그만 물어볼게요'
          : '일어났어요',
      note: [
        if (hadBackups) '예비 알람도 같이 껐어요.',
        if (session.asksAt case final asks?)
          session.isRehearsal
              ? '진짜 알람은 5분 뒤에 한 번만 더 물어봐요.'
              : '${_clock(asks)}에 한 번만 더 물어볼게요.',
      ].join(' ').nullIfEmpty,
      children: [
        if (page.leavesAt != null || page.startsAt != null)
          WakeTimes(
            times: [
              if (page.leavesAt case final leaves?)
                (DutyWords.clockOf(leaves), '출발'),
              if (page.startsAt case final starts?)
                (DutyWords.clockOf(starts), '시작'),
              if (page.endsAt case final ends?) (DutyWords.clockOf(ends), '퇴근'),
            ],
          ),
        if ((page.day, line) case (final day?, final line?)
            when page.isTogether && !session.isRehearsal)
          WakeMates(day: AppUtils.formatIsoDate(day), line: line),
        if (session.isRehearsal)
          WakeButton(label: '설정으로 돌아가기', onTap: onClose)
        else if (openRoster != null) ...[
          WakeButton(label: '근무표 보기', onTap: openRoster),
          WakeAsides(
            children: [WakeAside(label: '닫기', onTap: onClose)],
          ),
        ] else
          WakeButton(label: '닫기', onTap: onClose),
      ],
    );
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// The time above and the card below, or next to each other where a phone lies
/// on its side.
class _Page extends StatelessWidget {
  const _Page({required this.head, required this.card});

  final Widget head;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final inset = media.padding;
    // An iPhone has room for the card right above its line at the foot.
    final foot = defaultTargetPlatform == TargetPlatform.iOS
        ? math.max(14.0, inset.bottom - 18)
        : inset.bottom + 12;
    final time = FittedBox(fit: BoxFit.scaleDown, child: head);
    final frame = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: SizedBox(width: double.infinity, child: card),
    );
    if (size.width > size.height && size.height < 560) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          inset.left + 16,
          inset.top + 12,
          inset.right + 16,
          foot,
        ),
        child: Row(
          spacing: 16,
          children: [
            Expanded(child: Center(child: time)),
            Expanded(
              child: Center(child: SingleChildScrollView(child: frame)),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(12, inset.top, 12, foot),
      child: Column(
        children: [
          SizedBox(height: (size.height * .06).clamp(8, 53)),
          Expanded(
            child: Align(alignment: Alignment.topCenter, child: time),
          ),
          ConstrainedBox(
            // The time stays to be seen above the largest letters.
            constraints: BoxConstraints(maxHeight: size.height * .72),
            child: SingleChildScrollView(child: frame),
          ),
        ],
      ),
    );
  }
}

class _FadesIn extends StatelessWidget {
  const _FadesIn({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween<double>(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240),
    curve: Curves.easeOut,
    builder: (context, opacity, child) =>
        Opacity(opacity: opacity, child: child),
    child: child,
  );
}
