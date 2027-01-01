import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/plans/plan.dart';
import 'package:duty_it/app/core/plans/plan_fit.dart';
import 'package:duty_it/app/core/plans/plan_words.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/duty/duty_colors.dart';
import 'package:duty_it/app/widgets/app_animated_size.dart';
import 'package:duty_it/gen/fonts.gen.dart';
import 'package:flutter/material.dart';

/// What was understood of an appointment: when it is, and how that goes with
/// the rest of one's days.
class PlanSummary extends StatelessWidget {
  const PlanSummary({
    super.key,
    required this.plan,
    required this.today,
    required this.notes,
    required this.onOtherDay,
  });

  final Plan plan;
  final DateTime today;
  final List<PlanNote> notes;

  /// Leads to days further away than the week around it.
  final VoidCallback onOtherDay;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final days = PlanWords.days(plan, today: today);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
      decoration: BoxDecoration(
        color: colors.mutedSurface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppUtils.keepWords(days),
                        semanticsLabel: days,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.3,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        PlanWords.hours(plan),
                        style: TextStyle(
                          color: colors.secondaryText,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              TextButton(
                onPressed: onOtherDay,
                style: TextButton.styleFrom(
                  foregroundColor: colors.secondaryText,
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  textStyle: const TextStyle(
                    // A button's own style replaces the theme's font.
                    fontFamily: FontFamily.pretendard,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('다른 날'),
                    Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
          AppAnimatedSize(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final note in notes) _NoteLine(note)],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoteLine extends StatelessWidget {
  const _NoteLine(this.note);

  final PlanNote note;

  static IconData _iconOf(PlanNoteKind kind) => switch (kind) {
    PlanNoteKind.fits => Icons.check_rounded,
    PlanNoteKind.duty => Icons.schedule_rounded,
    PlanNoteKind.sleep => Icons.bedtime_outlined,
    PlanNoteKind.early => Icons.alarm_rounded,
    PlanNoteKind.other => Icons.event_note_outlined,
    PlanNoteKind.unsure => Icons.info_outline_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final duty = DutyColors.of(context);
    final PlanNote(:kind, :text, :isCareful) = note;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(top: 6, right: 8),
        padding: isCareful
            ? const EdgeInsets.fromLTRB(10, 7, 12, 7)
            : const EdgeInsets.symmetric(vertical: 1),
        decoration: isCareful
            ? BoxDecoration(
                color: duty.warnSurface,
                borderRadius: BorderRadius.circular(10),
              )
            : null,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                _iconOf(kind),
                size: 17,
                color: isCareful
                    ? duty.warnSurfaceInk
                    : kind == PlanNoteKind.fits
                    ? duty.ok
                    : colors.muted,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                AppUtils.keepWords(text),
                semanticsLabel: text,
                style: TextStyle(
                  color: isCareful ? duty.warnSurfaceInk : colors.text,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.2,
                  height: 1.45,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
