import 'package:duty_it/app/core/constants/app_colors.dart';
import 'package:duty_it/app/core/enums/facility_type.dart';
import 'package:duty_it/app/core/enums/work_region.dart';
import 'package:duty_it/app/modules/job/widgets/list/job_condition_words.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/widgets/app_bottom_sheet_handle.dart';
import 'package:duty_it/app/widgets/app_normal_button.dart';
import 'package:duty_it/app/widgets/category_tag.dart';
import 'package:duty_it/app/widgets/duit_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The frame of a sheet that changes one of the list's conditions. Its
/// button stays in reach while the choices scroll.
class _ConditionSheet extends StatelessWidget {
  const _ConditionSheet({
    required this.title,
    required this.children,
    this.onApply,
  });

  static Future<T?> show<T>(BuildContext context, WidgetBuilder builder) =>
      showDuitBottomSheet<T>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: builder,
      );

  final String title;
  final List<Widget> children;

  /// Null while a choice applies itself.
  final VoidCallback? onApply;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppBottomSheetHandle(),
        Flexible(
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: context.colors.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.3,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                ...children,
              ],
            ),
          ),
        ),
        if (onApply case final onApply?)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: AppNormalButton(text: '적용하기', onTap: onApply),
          ),
      ],
    ),
  );
}

/// A choice in words, with a line on what it brings.
class _Option extends StatelessWidget {
  const _Option({
    required this.title,
    required this.note,
    required this.isSelected,
    required this.onTap,
    this.isExclusive = true,
    this.icon,
  });

  final String title;
  final String note;
  final bool isSelected;
  final VoidCallback onTap;

  /// Whether choosing it takes the place of another.
  final bool isExclusive;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Semantics(
        button: true,
        checked: isSelected,
        // Without it iOS reads a switch that cannot be used.
        enabled: true,
        inMutuallyExclusiveGroup: isExclusive,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: colors.accent),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: isSelected ? colors.accent : colors.text,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        note,
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 13,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.check_rounded,
                  size: 22,
                  color: isSelected ? colors.accent : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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

class _ChipsTitle extends StatelessWidget {
  const _ChipsTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 6),
    child: Text(
      text,
      style: TextStyle(
        color: context.colors.text,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.4,
      ),
    ),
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
  ) => _ConditionSheet.show(context, (_) => JobWhoSheet(selected: selected));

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
    return _ConditionSheet(
      title: '어떤 간호사로 찾고 있나요?',
      onApply: _picksYears ? () => _apply({..._others, ..._careers}) : null,
      children: [
        for (final (career, note) in const [
          (JobCareerFilter.graduate, '졸업을 앞두고 있어요'),
          (JobCareerFilter.entry, '면허가 있고 경력은 없어요'),
        ])
          _Option(
            title: career.displayName,
            note: note,
            isSelected: _others.contains(career),
            onTap: () => _apply({career}),
          ),
        _Option(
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
        _Option(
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
  }) => _ConditionSheet.show(
    context,
    (_) => JobWhereSheet(selected: selected, offersNearby: offersNearby),
  );

  @override
  State<JobWhereSheet> createState() => _JobWhereSheetState();
}

class _JobWhereSheetState extends State<JobWhereSheet> {
  late Set<WorkRegion> _regions = {...widget.selected};

  void _toggle(Set<WorkRegion> regions) => setState(() {
    if (regions.isEmpty) {
      _regions = {};
    } else if (_regions.containsAll(regions)) {
      _regions.removeAll(regions);
    } else {
      _regions.addAll(regions);
    }
  });

  bool _has(Set<WorkRegion> regions) =>
      regions.isEmpty ? _regions.isEmpty : _regions.containsAll(regions);

  @override
  Widget build(BuildContext context) => _ConditionSheet(
    title: '어디에서 찾을까요?',
    onApply: () => Navigator.of(context).pop(JobRegionsPlace(_regions)),
    children: [
      if (widget.offersNearby)
        _Option(
          title: '내 주변',
          note: '현재 위치에서 가까운 공고를 모아 볼게요',
          icon: Icons.near_me_rounded,
          isSelected: false,
          onTap: () => Navigator.of(context).pop(const JobNearbyPlace()),
        ),
      const _ChipsTitle('권역'),
      _Chips(
        children: [
          for (final MapEntry(key: name, value: regions)
              in WidgetRegions.groups.entries)
            CategoryTag(
              name: name,
              isSelected: _has(regions),
              onTap: () => _toggle(regions),
            ),
        ],
      ),
      const _ChipsTitle('시·도'),
      _Chips(
        children: [
          for (final region in supportedJobFilterWorkRegions)
            CategoryTag(
              name: region.displayName,
              isSelected: _has({region}),
              onTap: () => _toggle({region}),
            ),
        ],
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
  ) => _ConditionSheet.show(context, (_) => JobWhatSheet(selected: selected));

  @override
  State<JobWhatSheet> createState() => _JobWhatSheetState();
}

class _JobWhatSheetState extends State<JobWhatSheet> {
  late final Set<FacilityType> _types = {...widget.selected};

  @override
  Widget build(BuildContext context) => _ConditionSheet(
    title: '어떤 곳을 찾고 있나요?',
    // All of them is the same as any.
    onApply: () => Navigator.of(context).pop(
      _types.length == FacilityType.values.length ? <FacilityType>{} : _types,
    ),
    children: [
      _Option(
        title: '전체',
        note: '기관 유형을 가리지 않고 볼게요',
        isExclusive: false,
        isSelected: _types.isEmpty,
        onTap: () => setState(_types.clear),
      ),
      for (final type in FacilityType.values)
        _Option(
          title: type.displayName,
          note: switch (type) {
            FacilityType.hospital => '대학병원, 종합병원, 의원',
            FacilityType.careHospital => '요양병원, 노인전문병원',
            FacilityType.careFacility => '요양원, 주간보호센터, 방문간호',
            FacilityType.other => '기업, 교육원, 산후조리원 등',
          },
          isExclusive: false,
          isSelected: _types.contains(type),
          onTap: () => setState(() {
            if (!_types.remove(type)) _types.add(type);
          }),
        ),
    ],
  );
}
