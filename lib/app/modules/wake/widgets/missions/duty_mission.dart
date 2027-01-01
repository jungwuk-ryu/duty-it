import 'dart:math' as math;

import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:duty_it/app/core/theme/app_theme.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_letter.dart';
import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/mission_choices.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:flutter/material.dart';

/// Picks today's duty out of four.
class DutyMission extends StatefulWidget {
  const DutyMission({
    super.key,
    required this.session,
    required this.aside,
    this.chance,
  });

  final WakeSession session;
  final Widget aside;
  final math.Random? chance;

  @override
  State<DutyMission> createState() => _DutyMissionState();
}

class _DutyMissionState extends State<DutyMission> {
  late final _chance = widget.chance ?? math.Random();
  late final DutyType _today = widget.session.call!.page.duties.first;
  late final List<DutyType> _order = [...widget.session.call!.page.duties]
    ..shuffle(_chance);
  bool _isWrong = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final day = session.call?.page.day;
    return WakeCard(
      title: '오늘은 어떤 날이에요?',
      note: session.isWon
          ? WakeCard.done
          : _isWrong
          ? '달력에는 다른 근무로 적혀 있어요'
          : session.because ??
                (day == null ? null : DutyWords.dateWithWeekday(day)),
      noteColor: _isWrong && !session.isWon
          ? WakeColors.wrong
          : WakeColors.quiet,
      children: [
        MissionChoices<DutyType>(
          options: _order,
          answer: _today,
          isDone: session.isWon,
          height: 92,
          onRight: session.win,
          onWrong: () {
            session.touch();
            setState(() => _isWrong = true);
          },
          // Whoever taps them one after the other has to look again.
          onRecovered: () => setState(() => _order.shuffle(_chance)),
          builder: (duty) => Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              // By daylight: they have to be told apart at a glance.
              Theme(
                data: AppTheme.light,
                child: ExcludeSemantics(child: DutyTile(duty, size: 44)),
              ),
              Text(
                duty.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.3,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        widget.aside,
      ],
    );
  }
}
