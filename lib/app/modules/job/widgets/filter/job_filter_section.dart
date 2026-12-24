import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/widgets.dart';

/// One of the filter's conditions: its name, the choices, and what they bring
/// where that is not plain to see. The note comes last, so that the choices
/// stay under the finger as it changes.
class JobFilterSection extends StatelessWidget {
  const JobFilterSection({
    super.key,
    required this.title,
    required this.child,
    this.note,
  });

  final String title;
  final Widget child;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final note = this.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              color: colors.text,
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: -.4,
              height: 1.4,
            ),
          ),
        ),
        const SizedBox(height: 12),
        child,
        AnimatedSize(
          duration: DuoMotion.durationOf(context) == Duration.zero
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: note == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    AppUtils.keepWords(note),
                    semanticsLabel: note,
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
