import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/condition_sheet.dart';
import 'package:duty_it/app/widgets/region_map.dart';
import 'package:flutter/material.dart';

class _Chips extends StatelessWidget {
  const _Chips({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [for (final child in children) IntrinsicWidth(child: child)],
  );
}

/// Whom the list is for. Most choices apply at once; a nurse with experience
/// can say how much first.
class JobWhoSheet extends StatefulWidget {
  const JobWhoSheet({super.key, required this.selected});

  final Set<JobCareerFilter> selected;

  static Future<Set<JobCareerFilter>?> show(
    BuildContext context,
    Set<JobCareerFilter> selected,
  ) => ConditionSheet.show(context, (_) => JobWhoSheet(selected: selected));

  static final experienced = {
    for (final career in supportedJobFilterCareers)
      if (career.isExperienced) career,
  };

  @override
  State<JobWhoSheet> createState() => _JobWhoSheetState();
}

class _JobWhoSheetState extends State<JobWhoSheet> {
  late Set<JobCareerFilter> _careers = {
    for (final career in widget.selected)
      if (career.isExperienced) career,
  };
  late bool _picksYears = _careers.isNotEmpty;

  /// Chosen beside the years on the filter page, and kept until one of the
  /// choices here takes their place.
  late Set<JobCareerFilter> _others = widget.selected.difference(_careers);

  void _apply(Set<JobCareerFilter> careers) =>
      Navigator.of(context).pop(careers);

  void _toggle(JobCareerFilter career) => setState(() {
    // From all of them, a pick narrows down to itself.
    if (_isEveryYear) {
      _careers = {career};
    } else if (!_careers.remove(career)) {
      _careers.add(career);
    }
    if (_careers.isEmpty) _careers = {...JobWhoSheet.experienced};
  });

  bool get _isEveryYear => _careers.length == JobWhoSheet.experienced.length;

  @override
  Widget build(BuildContext context) {
    return ConditionSheet(
      title: '어떤 간호사로 찾고 있나요?',
      onApply: _picksYears ? () => _apply({..._others, ..._careers}) : null,
      children: [
        for (final (career, note) in const [
          (JobCareerFilter.graduate, '졸업을 앞두고 있어요'),
          (JobCareerFilter.entry, '면허가 있고 경력은 없어요'),
        ])
          ConditionOption(
            title: career.displayName,
            note: note,
            isSelected: _others.contains(career),
            onTap: () => _apply({career}),
          ),
        ConditionOption(
          title: '경력 간호사',
          note: '경력을 찾는 공고만 볼게요',
          isSelected: _picksYears,
          onTap: () => setState(() {
            _picksYears = true;
            _others = const {};
            if (_careers.isEmpty) _careers = {...JobWhoSheet.experienced};
          }),
        ),
        AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: !_picksYears
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _Chips(
                    children: [
                      CategoryTag(
                        name: '전체',
                        isSelected: _isEveryYear,
                        onTap: () => setState(
                          () => _careers = {...JobWhoSheet.experienced},
                        ),
                      ),
                      for (final career in JobWhoSheet.experienced)
                        CategoryTag(
                          name: JobConditionWords.years(career),
                          isSelected:
                              !_isEveryYear && _careers.contains(career),
                          onTap: () => _toggle(career),
                        ),
                    ],
                  ),
                ),
        ),
        ConditionOption(
          title: '모두 보기',
          note: '경력을 가리지 않고 볼게요',
          isSelected: !_picksYears && _others.isEmpty,
          onTap: () => _apply(const {}),
        ),
      ],
    );
  }
}

sealed class JobPlace {
  const JobPlace();
}

/// Around where the phone is.
class JobNearbyPlace extends JobPlace {
  const JobNearbyPlace();
}

class JobRegionsPlace extends JobPlace {
  const JobRegionsPlace(this.regions);

  /// Empty for the whole country.
  final Set<WorkRegion> regions;
}

/// Where to look: around here, or in any number of regions.
class JobWhereSheet extends StatefulWidget {
  const JobWhereSheet({
    super.key,
    required this.selected,
    required this.offersNearby,
  });

  final Set<WorkRegion> selected;
  final bool offersNearby;

  static Future<JobPlace?> show(
    BuildContext context,
    Set<WorkRegion> selected, {
    required bool offersNearby,
  }) => ConditionSheet.show(
    context,
    (_) => JobWhereSheet(selected: selected, offersNearby: offersNearby),
  );

  @override
  State<JobWhereSheet> createState() => _JobWhereSheetState();
}

class _JobWhereSheetState extends State<JobWhereSheet> {
  late Set<WorkRegion> _regions = {...widget.selected};

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '어디에서 찾을까요?',
    onApply: () => Navigator.of(context).pop(JobRegionsPlace(_regions)),
    children: [
      if (widget.offersNearby)
        ConditionOption(
          title: '내 주변',
          note: '현재 위치에서 가까운 공고를 모아 볼게요',
          icon: Icons.near_me_rounded,
          isSelected: false,
          onTap: () => Navigator.of(context).pop(const JobNearbyPlace()),
        ),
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

/// What kinds of employers to look at.
class JobWhatSheet extends StatefulWidget {
  const JobWhatSheet({super.key, required this.selected});

  final Set<FacilityType> selected;

  static Future<Set<FacilityType>?> show(
    BuildContext context,
    Set<FacilityType> selected,
  ) => ConditionSheet.show(context, (_) => JobWhatSheet(selected: selected));

  @override
  State<JobWhatSheet> createState() => _JobWhatSheetState();
}

class _JobWhatSheetState extends State<JobWhatSheet> {
  late final Set<FacilityType> _types = {...widget.selected};

  @override
  Widget build(BuildContext context) => ConditionSheet(
    title: '어떤 곳을 찾고 있나요?',
    // All of them is the same as any.
    onApply: () => Navigator.of(context).pop(
      _types.length == FacilityType.values.length ? <FacilityType>{} : _types,
    ),
    children: [
      ConditionOption(
        title: '전체',
        note: '기관 유형을 가리지 않고 볼게요',
        isExclusive: false,
        isSelected: _types.isEmpty,
        onTap: () => setState(_types.clear),
      ),
      for (final type in FacilityType.values)
        ConditionOption(
          title: type.displayName,
          note: JobConditionWords.examplesOf(type),
          isExclusive: false,
          isSelected: _types.contains(type),
          onTap: () => setState(() {
            if (!_types.remove(type)) _types.add(type);
          }),
        ),
    ],
  );
}
