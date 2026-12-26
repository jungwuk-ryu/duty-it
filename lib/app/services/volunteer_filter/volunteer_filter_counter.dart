import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/enums/volunteer_eligibility.dart';
import 'package:duty_it/app/core/models/volunteer_free_time.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_filter.dart';
import 'package:duty_it/app/services/volunteer_filter/volunteer_search.dart';

/// A condition that can be the one that leaves nothing.
enum VolunteerFilterPart {
  freeTime,
  regions,
  categories,
  online,
  eligibility;

  VolunteerFilter liftedFrom(VolunteerFilter filter) => switch (this) {
    freeTime => filter.copyWith(freeTime: const VolunteerFreeTime()),
    regions => filter.copyWith(regions: const {}),
    categories => filter.copyWith(categories: const {}),
    online => filter.copyWith(online: () => null),
    eligibility => filter.copyWith(eligibility: VolunteerEligibility.all),
  };
}

/// How many programs a filter leaves.
class VolunteerFilterCount {
  const VolunteerFilterCount({
    this.certain = 0,
    this.unsure = 0,
    this.isAtLeast = false,
    this.wayOut,
  });

  /// Those known to run when the person is free.
  final int certain;

  /// Where there are none of those: the ones nobody can tell it of.
  final int unsure;

  /// There are more, not counted.
  final bool isAtLeast;

  /// Where nothing is left: the one condition without which there would be
  /// the most.
  final ({VolunteerFilterPart part, VolunteerFilterCount count})? wayOut;

  int get total => certain + unsure;
}

/// Counts the programs a filter leaves in the list it was opened from, by the
/// same search the list goes by, since the server gives no count.
class VolunteerFilterCounter {
  VolunteerFilterCounter({this.keyword});

  final String? keyword;

  /// Lets a few quick picks pass as one before asking the server.
  static const Duration _settling = Duration(milliseconds: 300);

  /// A number is not worth more requests than this for nothing.
  static const int _patience = 12;

  final _known = <VolunteerFilter, VolunteerFilterCount>{};

  /// Null when nobody can tell, or once [isCurrent] says it no longer
  /// matters.
  Future<VolunteerFilterCount?> count(
    VolunteerFilter filter, {
    required bool Function() isCurrent,
  }) async {
    if (_known[filter] case final count?) return count;
    await Future<void>.delayed(_settling);
    if (!isCurrent()) return null;
    var count = await _countOf(filter, isCurrent);
    if (count == null) return null;
    if (count.total == 0) {
      final wayOut = await _wayOutOf(filter, isCurrent);
      if (!isCurrent()) return null;
      count = VolunteerFilterCount(wayOut: wayOut);
    }
    return _known[filter] = count;
  }

  Future<VolunteerFilterCount?> _countOf(
    VolunteerFilter filter,
    bool Function() isCurrent,
  ) async {
    final search = VolunteerSearch(filter, keyword: keyword);
    final RequestResult<VolunteerStretch> result;
    try {
      result = await search.load(
        VolunteerSearch.beginning,
        size: VolunteerSearch.mostAtOnce,
        patience: _patience,
        isCurrent: isCurrent,
        isShown: (_) => false,
      );
    } catch (_) {
      // The list shows what went wrong. Here only the number is missing.
      return null;
    }
    if (result is! RequestSuccess<VolunteerStretch>) return null;
    final (:programs, :next) = result.data;
    final certain = programs.where(search.isSure).length;
    final unsure = programs.length - certain;
    return VolunteerFilterCount(
      certain: certain,
      unsure: certain > 0 ? 0 : unsure,
      // Once the certain are through, only unsure ones are left to come.
      isAtLeast:
          next != null &&
          (unsure > 0 || next.part == VolunteerSearchPart.certain),
    );
  }

  Future<({VolunteerFilterPart part, VolunteerFilterCount count})?> _wayOutOf(
    VolunteerFilter filter,
    bool Function() isCurrent,
  ) async {
    final eased = [
      for (final part in VolunteerFilterPart.values)
        if (part.liftedFrom(filter) case final eased when eased != filter)
          (part: part, filter: eased),
    ];
    final counts = await Future.wait([
      for (final way in eased) _countOf(way.filter, isCurrent),
    ]);
    ({VolunteerFilterPart part, VolunteerFilterCount count})? best;
    for (final (index, count) in counts.indexed) {
      if (count != null && count.total > (best?.count.total ?? 0)) {
        best = (part: eased[index].part, count: count);
      }
    }
    return best;
  }
}
