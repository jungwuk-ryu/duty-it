import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/utils/job_contract.dart';
import 'package:duty_it/app/core/utils/job_text.dart';
import 'package:duty_it/app/core/utils/job_welfare.dart';
import 'package:duty_it/app/modules/job/widgets/detail/job_detail_section.dart';
import 'package:duty_it/app/widgets/expandable_text.dart';
import 'package:duty_it/app/widgets/fact_chip.dart';
import 'package:flutter/material.dart';

/// What comes with the job: benefits first, then the contract and insurance.
class JobDetailTerms extends StatelessWidget {
  const JobDetailTerms({
    super.key,
    required this.welfare,
    required this.contract,
  });

  final JobWelfare welfare;
  final JobContract? contract;

  @override
  Widget build(BuildContext context) {
    final JobWelfare(:perks, :insurance, :retirement, :accessibility, :text) =
        welfare;
    final contract = this.contract;
    final rows = [
      if (contract != null)
        ('고용 형태', [contract.label, ...contract.notes].join(' · ')),
      if (insurance != null) ('보험', insurance),
      if (retirement != null) ('퇴직', retirement),
      if (accessibility.isNotEmpty) ('편의시설', accessibility.join(' · ')),
    ];
    return JobDetailSection(
      part: JobDetailPart.terms,
      headline: welfare.headline,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (perks.isNotEmpty) _Perks(perks),
          if (text != null)
            Padding(
              padding: EdgeInsets.only(top: perks.isEmpty ? 0 : 12),
              child: ExpandableText(text, lines: 6),
            ),
          if (rows.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(
                top: perks.isEmpty && text == null ? 0 : 18,
              ),
              child: Column(
                children: [
                  for (final (index, (label, value)) in rows.indexed)
                    Padding(
                      padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
                      child: _Term(
                        label: label,
                        value: value,
                        otherwise: label == '고용 형태'
                            ? contract?.otherwise
                            : null,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The benefits as chips, the first of them where there are many.
class _Perks extends StatefulWidget {
  const _Perks(this.perks);

  final List<String> perks;

  @override
  State<_Perks> createState() => _PerksState();
}

class _PerksState extends State<_Perks> {
  bool _expanded = false;

  static const _folded = 8;

  @override
  Widget build(BuildContext context) {
    final perks = widget.perks;
    // One or two more are shown rather than hidden behind a button.
    final folds = perks.length > _folded + 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final perk
                in folds && !_expanded ? perks.take(_folded) : perks)
              FactChip(icon: _icon(perk), text: perk),
          ],
        ),
        if (folds)
          ReadMoreButton(
            expanded: _expanded,
            onPressed: () => setState(() => _expanded = !_expanded),
          ),
      ],
    );
  }

  static IconData? _icon(String perk) => switch (perk) {
    _ when perk.contains('기숙사') || perk.contains('숙소') => Icons.bed_rounded,
    _ when perk.contains('통근') || perk.contains('셔틀') =>
      Icons.directions_bus_rounded,
    _ when perk.contains('교육') || perk.contains('연수') => Icons.school_rounded,
    _ when RegExp('식당|식사|중식|석식|야식|카페').hasMatch(perk) =>
      Icons.restaurant_rounded,
    _ when RegExp('자녀|학자금|어린이집|육아|출산').hasMatch(perk) =>
      Icons.child_care_rounded,
    _ when perk.contains('주차') || perk.contains('차량') =>
      Icons.directions_car_rounded,
    _ when RegExp('검진|의료비|진료비').hasMatch(perk) => Icons.favorite_rounded,
    _ => null,
  };
}

class _Term extends StatelessWidget {
  const _Term({required this.label, required this.value, this.otherwise});

  final String label;
  final String value;

  /// The posting's own words, where they say something else.
  final String? otherwise;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 76 * MediaQuery.textScalerOf(context).scale(14) / 14,
            child: Text(
              label,
              style: TextStyle(color: colors.muted, fontSize: 14, height: 1.5),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
                if (otherwise case final words?)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: JobDetailCaution(
                      JobText.inText(words),
                      fontSize: 13.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
