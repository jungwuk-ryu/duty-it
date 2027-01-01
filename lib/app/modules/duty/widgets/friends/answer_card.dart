import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/widgets/duty_card.dart';
import 'package:duty_it/app/modules/duty/widgets/friends/friend_face.dart';
import 'package:duty_it/app/modules/duty/widgets/two_buttons.dart';
import 'package:flutter/material.dart';

/// Somebody, what they want, and the two answers to it.
class AnswerCard extends StatelessWidget {
  const AnswerCard({
    super.key,
    required this.face,
    required this.title,
    required this.lines,
    required this.no,
    required this.onNo,
    required this.yes,
    required this.onYes,
    this.trailing,
    this.margin = const EdgeInsets.fromLTRB(16, 10, 16, 0),
  });

  final FriendFace face;
  final String title;
  final List<String> lines;
  final Widget? trailing;
  final String no;
  final VoidCallback onNo;
  final String yes;
  final VoidCallback onYes;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DutyCardFrame(
      margin: margin,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              face,
              const SizedBox(width: 12),
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppUtils.keepWords(title),
                        semanticsLabel: title,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.4,
                        ),
                      ),
                      for (final line in lines)
                        Text(
                          AppUtils.keepWords(line),
                          semanticsLabel: line,
                          style: TextStyle(
                            color: colors.secondaryText,
                            fontSize: 13.5,
                            height: 1.5,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          TwoButtons(quiet: no, onQuiet: onNo, main: yes, onMain: onYes),
        ],
      ),
    );
  }
}
