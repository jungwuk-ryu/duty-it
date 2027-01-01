import 'package:duty_it/app/modules/wake/controllers/wake_session.dart';
import 'package:duty_it/app/modules/wake/widgets/missions/mission_choices.dart';
import 'package:duty_it/app/modules/wake/widgets/wake_card.dart';
import 'package:flutter/material.dart';

/// Works out the drops of a drip. It takes the head, and nothing else.
class DripMission extends StatefulWidget {
  const DripMission({super.key, required this.session, required this.aside});

  final WakeSession session;
  final Widget aside;

  @override
  State<DripMission> createState() => _DripMissionState();
}

class _DripMissionState extends State<DripMission> {
  static const _questions = [
    (amount: '1,000', hours: 8, drops: 42, offers: [28, 42, 56, 84]),
    (amount: '500', hours: 5, drops: 33, offers: [17, 25, 33, 50]),
    (amount: '1,500', hours: 24, drops: 21, offers: [12, 21, 31, 42]),
  ];

  late final _question =
      _questions[(widget.session.call?.page.day?.day ?? 0) % _questions.length];
  bool _isWrong = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final (:amount, :hours, :drops, :offers) = _question;
    return WakeCard(
      title: '${amount}mL를 $hours시간 동안 줘요',
      note: session.isWon
          ? WakeCard.done
          : _isWrong
          ? '조금 달라요. 천천히 다시 해 봐요'
          : '1mL에 20방울이면 1분에 몇 방울일까요?',
      noteColor: _isWrong && !session.isWon
          ? WakeColors.wrong
          : WakeColors.quiet,
      children: [
        MissionChoices<int>(
          options: offers,
          answer: drops,
          isDone: session.isWon,
          height: 60,
          onRight: session.win,
          onWrong: () {
            session.touch();
            setState(() => _isWrong = true);
          },
          builder: (offer) => Text(
            '$offer',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w800,
              height: 1.2,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
        widget.aside,
      ],
    );
  }
}
