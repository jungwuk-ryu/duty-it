import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:flutter/material.dart';

/// Asks something of whoever looks at a calendar, in one line that can be sent
/// away.
class CalendarLine extends StatelessWidget {
  const CalendarLine({
    super.key,
    required this.sign,
    required this.question,
    required this.answer,
    required this.onTap,
    required this.closing,
    required this.onClose,
  });

  final Widget sign;
  final String question;
  final String answer;
  final VoidCallback onTap;

  /// What the button at the end does.
  final String closing;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: Material(
        color: colors.subtleSurface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 0, 11),
                    child: Row(
                      children: [
                        sign,
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: '$question\n',
                              children: [
                                TextSpan(
                                  text: AppUtils.keepWords(answer),
                                  style: TextStyle(
                                    color: colors.link,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: closing,
              onPressed: onClose,
              icon: Icon(Icons.close_rounded, size: 18, color: colors.muted),
              constraints: const BoxConstraints.tightFor(width: 44, height: 44),
            ),
          ],
        ),
      ),
    );
  }
}
