import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/modules/job/controllers/job_filter_view_controller.dart';
import 'package:duty_it/app/modules/job/widgets/filter/job_filter_section.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/widgets/duo_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

/// What kinds of employers to look at, each with the names people know.
class JobFilterFacilitySection extends GetView<JobFilterViewController> {
  const JobFilterFacilitySection({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final picked = controller.filter.facilityTypes;
    return JobFilterSection(
      title: '기관',
      note: picked.isEmpty
          ? '고르지 않으면 모두 볼게요'
          : '${JobConditionWords.what(picked)} 공고를 볼게요',
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 8.0;
          const types = FacilityType.values;
          final cards = [
            for (final type in types)
              _FacilityCard(
                type: type,
                isPicked: picked.contains(type),
                onTap: () {
                  HapticFeedback.selectionClick();
                  controller.toggleFacilityType(type);
                },
              ),
          ];
          final fitsTwo =
              constraints.maxWidth >=
              MediaQuery.textScalerOf(context).scale(280);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: fitsTwo
                ? [
                    for (var i = 0; i < cards.length; i += 2)
                      IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: gap,
                          children: [
                            for (final card in cards.skip(i).take(2))
                              Expanded(child: card),
                          ],
                        ),
                      ),
                  ]
                : cards,
          );
        },
      ),
    );
  });
}

class _FacilityCard extends StatelessWidget {
  const _FacilityCard({
    required this.type,
    required this.isPicked,
    required this.onTap,
  });

  final FacilityType type;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final examples = JobConditionWords.examplesOf(type);
    final radius = BorderRadius.circular(14);
    return Semantics(
      label: '${type.displayName}, $examples',
      button: true,
      selected: isPicked,
      excludeSemantics: true,
      onTap: onTap,
      child: AnimatedContainer(
        duration: DuoMotion.durationOf(context) == Duration.zero
            ? Duration.zero
            : const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isPicked ? colors.accentSurface : colors.mutedSurface,
          borderRadius: radius,
          border: Border.all(
            color: isPicked ? colors.accent : colors.mutedSurface,
            width: 1.5,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: radius,
            splashFactory: NoSplash.splashFactory,
            highlightColor: colors.text.withValues(alpha: .05),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      type.displayName,
                      style: TextStyle(
                        color: isPicked ? colors.accent : colors.text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.3,
                        height: 1.4,
                      ),
                    ),
                  ),
                  Text(
                    AppUtils.keepWords(examples),
                    style: TextStyle(
                      color: colors.secondaryText,
                      fontSize: 12.5,
                      letterSpacing: -.2,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
