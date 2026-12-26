import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/modules/volunteer/widgets/list/volunteer_condition_words.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/region_map.dart';
import 'package:flutter/material.dart';

/// Whom the list is for. A choice applies at once.
class VolunteerWhoSheet extends StatelessWidget {
  const VolunteerWhoSheet({super.key, required this.selected});

  final VolunteerEligibility selected;

  static Future<VolunteerEligibility?> show(
    BuildContext context,
    VolunteerEligibility selected,
  ) => ConditionSheet.show(
    context,
    (_) => VolunteerWhoSheet(selected: selected),
  );

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '누가 봉사하나요?',
    children: [
      for (final (eligibility, title) in const [
        (VolunteerEligibility.nursingStudent, '간호학생'),
        (VolunteerEligibility.nurse, '간호사'),
        (VolunteerEligibility.all, '모두 보기'),
      ])
        ConditionOption(
          title: title,
          note: VolunteerConditionWords.noteOf(eligibility),
          isSelected: selected == eligibility,
          onTap: () => Navigator.of(context).pop(eligibility),
        ),
    ],
  );
}

/// Where to go, in any number of regions.
class VolunteerWhereSheet extends StatefulWidget {
  const VolunteerWhereSheet({super.key, required this.selected});

  final Set<WorkRegion> selected;

  /// Comes back empty for the whole country.
  static Future<Set<WorkRegion>?> show(
    BuildContext context,
    Set<WorkRegion> selected,
  ) => ConditionSheet.show(
    context,
    (_) => VolunteerWhereSheet(selected: selected),
  );

  @override
  State<VolunteerWhereSheet> createState() => _VolunteerWhereSheetState();
}

class _VolunteerWhereSheetState extends State<VolunteerWhereSheet> {
  late Set<WorkRegion> _regions = widget.selected;

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '어디로 갈까요?',
    onApply: () => Navigator.of(context).pop(_regions),
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: RegionMap(
          picked: _regions,
          onChanged: (regions) => setState(() => _regions = regions),
        ),
      ),
    ],
  );
}

/// What to do there: any number of kinds, one at least.
class VolunteerWhatSheet extends StatefulWidget {
  const VolunteerWhatSheet({super.key, required this.filter});

  final VolunteerFilter filter;

  static Future<VolunteerFilter?> show(
    BuildContext context,
    VolunteerFilter filter,
  ) => ConditionSheet.show(context, (_) => VolunteerWhatSheet(filter: filter));

  @override
  State<VolunteerWhatSheet> createState() => _VolunteerWhatSheetState();
}

class _VolunteerWhatSheetState extends State<VolunteerWhatSheet> {
  late VolunteerFilter _filter = widget.filter;

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '어떤 봉사를 하고 싶나요?',
    onApply: () => Navigator.of(context).pop(_filter),
    children: [
      for (final category in VolunteerCategory.values)
        ConditionOption(
          title: category.displayName,
          note: VolunteerConditionWords.examplesOf(category),
          isExclusive: false,
          isSelected: _filter.effectiveCategories.contains(category),
          onTap: () =>
              setState(() => _filter = _filter.togglingCategory(category)),
        ),
    ],
  );
}
