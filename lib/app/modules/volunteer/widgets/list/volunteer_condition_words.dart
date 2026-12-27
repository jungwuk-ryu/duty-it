import 'package:duty_it/app/core/enums/volunteer_category.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/enums/weekday.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/core/utils/volunteer_text.dart';
import 'package:duty_it/app/services/home_widget/widget_text.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/widgets/filter_condition_chips.dart';
import 'package:flutter/foundation.dart';

/// The volunteer list's conditions in words, which make a sentence on its
/// filter page: "간호학생을 위한 수도권 간호 봉사".
abstract final class VolunteerConditionWords {
  /// What the list is kept to by [filter], but for when someone is free: the
  /// days above the list hold that.
  static List<FilterCondition<VolunteerFilter>> conditions(
    VolunteerFilter filter,
  ) => [
    if (filter.eligibility != VolunteerEligibility.all)
      FilterCondition(
        name: '참여 대상',
        label: '${who(filter.eligibility)} 참여 가능',
        without: filter.copyWith(eligibility: VolunteerEligibility.all),
      ),
    if (filter.regions.isNotEmpty)
      FilterCondition(
        name: '지역',
        label: where(filter),
        without: filter.copyWith(regions: const {}),
      ),
    if (filter.categories.isNotEmpty)
      FilterCondition(
        name: '분야',
        label: saysWhich(filter.categories)
            ? '${what(filter.categories)} 분야'
            : what(filter.categories),
        without: filter.copyWith(categories: const {}),
      ),
    if (filter.online case final online?)
      FilterCondition(
        name: '활동 방식',
        label: online ? '비대면' : '대면',
        without: filter.copyWith(online: () => null),
      ),
    if (!filter.includeUpcoming)
      FilterCondition(
        name: '모집 상태',
        label: '모집 중만',
        without: filter.copyWith(includeUpcoming: true),
      ),
  ];

  /// `간호학생·간호사`, `간호사`.
  static String who(VolunteerEligibility eligibility) =>
      eligibility == VolunteerEligibility.all
      ? '간호학생·간호사'
      : eligibility.displayName;

  /// What choosing [eligibility] leaves in the list.
  static String noteOf(VolunteerEligibility eligibility) =>
      switch (eligibility) {
        VolunteerEligibility.nursingStudent => '면허가 없어도 할 수 있는 봉사만 볼게요',
        VolunteerEligibility.nurse => '학생만 받는 봉사는 빼고 볼게요',
        VolunteerEligibility.all => '누가 하는 봉사든 모두 볼게요',
      };

  /// What follows [who].
  static String forWhom(VolunteerEligibility eligibility) =>
      eligibility == VolunteerEligibility.nursingStudent ? '을 위한' : '를 위한';

  /// `전국`, `수도권`, `서울 외 2곳`.
  static String where(VolunteerFilter filter) =>
      WidgetRegions.label(filter.regions);

  /// `보건·의료`, `병원·보건소`, `간호·돌봄`, `모든`.
  static String what(Set<VolunteerCategory> categories) {
    if (categories.length == VolunteerCategory.values.length) return '모든';
    if (categories.length == 1) {
      return switch (categories.single) {
        VolunteerCategory.nursing => '간호',
        VolunteerCategory.medicalSite => '병원·보건소',
        VolunteerCategory.healthCampaign => '건강 캠페인',
        VolunteerCategory.care => '돌봄',
        VolunteerCategory.other => '그 밖의',
      };
    }
    final isHealth =
        categories.isEmpty ||
        categories.containsAll(VolunteerCategory.defaultFeed);
    return [
      if (isHealth)
        '보건·의료'
      else ...[
        if (categories.contains(VolunteerCategory.nursing)) '간호',
        if (categories.contains(VolunteerCategory.medicalSite)) '병원',
        if (categories.contains(VolunteerCategory.healthCampaign)) '캠페인',
      ],
      if (categories.contains(VolunteerCategory.care)) '돌봄',
      if (categories.contains(VolunteerCategory.other)) '기타',
    ].join('·');
  }

  /// Whether [what] tells which ones they are and not what they are about, as
  /// `모든` and `그 밖의` do. Such a word comes before any other on them.
  static bool saysWhich(Set<VolunteerCategory> categories) =>
      categories.length == VolunteerCategory.values.length ||
      setEquals(categories, const {VolunteerCategory.other});

  /// What one does in each, as the postings have it.
  static String examplesOf(VolunteerCategory category) => switch (category) {
    VolunteerCategory.nursing => '간호 보조, 혈압·혈당 측정, 심폐소생술 교육',
    VolunteerCategory.medicalSite => '병원 안내, 환자 이동 돕기, 보건소',
    VolunteerCategory.healthCampaign => '헌혈, 금연, 치매 예방',
    VolunteerCategory.care => '요양원·장애인 시설 말벗, 식사 돕기',
    VolunteerCategory.other => '행사 진행, 물품 정리 등',
  };

  /// What [free] asks for, which some postings do not tell: `요일·시간`.
  static String asked(VolunteerFreeTime free) =>
      [if (free.asksDays) '요일', if (free.asksTime) '시간'].join('·');

  /// When someone is free, before a [verb]: `오늘 하는`, `1월 3일 토요일에
  /// 하는`, `주말 오전에 하는`. Null when that is any time.
  static String? when(
    VolunteerFreeTime free,
    String verb, {
    required DateTime today,
  }) {
    final days = _days(free, today);
    final times = free.asksTime ? VolunteerText.times(free.timeSlots) : null;
    if (days == null && times == null) return null;
    final particle = times == null && (days == '오늘' || days == '내일') ? '' : '에';
    return '${[?days, ?times].join(' ')}$particle $verb';
  }

  static String? _days(VolunteerFreeTime free, DateTime today) {
    if (free.days.isEmpty) {
      if (!free.asksDays) return null;
      final name = VolunteerText.days(free.weekdays)!;
      return name == '평일' || name == '주말' ? name : '$name요일';
    }
    final days = free.days.toList()..sort();
    if (days.length > 3) return '고른 날';
    if (days.length == 1) {
      final day = days.single;
      return switch (day.difference(today).inDays) {
        0 => '오늘',
        1 => '내일',
        _ => '${day.month}월 ${day.day}일 ${Weekday.of(day).shortName}요일',
      };
    }
    return [
      for (final (index, day) in days.indexed)
        index > 0 && day.month == days[index - 1].month
            ? '${day.day}일'
            : '${day.month}월 ${day.day}일',
    ].join('·');
  }
}
