import 'dart:async';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/models/job_postings_response.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/services/job_filter/job_filter_matcher.dart';
import 'package:duty_it/app/services/job_filter/models/job_filter.dart';
import 'package:duty_it/app/services/location/nearby_origin.dart';
import 'package:get/get.dart';

/// A condition that postings are held to once they are here, unlike the
/// region and the contract, which the server goes by.
enum JobFilterPart {
  career,
  shifts,
  facilities;

  JobFilter liftedFrom(JobFilter filter) => switch (this) {
    career => filter.copyWith(careerFilters: const {}),
    shifts => filter.copyWith(shifts: const {}),
    facilities => filter.copyWith(facilityTypes: const {}),
  };
}

/// How many postings a filter leaves in a list.
class JobFilterCount {
  const JobFilterCount(this.postings, {this.isAtLeast = false, this.wayOut})
    : isCounting = false;

  /// What has been found while the rest is still to come.
  const JobFilterCount.soFar(this.postings)
    : isAtLeast = true,
      isCounting = true,
      wayOut = null;

  final int postings;

  /// There may be more, not counted.
  final bool isAtLeast;
  final bool isCounting;

  /// Where nothing is left: the one condition without which there would be
  /// the most, and how many.
  final ({JobFilterPart part, int postings})? wayOut;
}

/// Counts the postings a filter leaves in the list it was opened from, by the
/// same requests and rules the list goes by, since the server gives no count.
class JobFilterCounter {
  JobFilterCounter({this.searchKeyword, this.isBookmarks = false, this.origin});

  final String? searchKeyword;
  final bool isBookmarks;
  final NearbyOrigin? origin;

  /// So many are plenty to look through, and it stops there.
  static const int plenty = 100;

  static const int _pageSize = 100;
  static const int _mostPages = 20;

  /// Lets a few quick picks pass as one before asking the server.
  static const Duration _settling = Duration(milliseconds: 300);

  /// The postings of the last few filters as far as they were loaded, by what
  /// the server was asked for, so that the rest of a filter counts at once.
  final _lists = <String, _LoadedPostings>{};
  static const int _keptLists = 6;

  /// Each posting once, however many of the lists it is in, along with what
  /// has been read from it.
  final _postings = <int, JobPosting>{};

  /// Null when nobody can tell, or once [isCurrent] says it no longer
  /// matters. Calls [onWait] with what it has, if anything, before it has to
  /// wait for the server.
  Future<JobFilterCount?> count(
    JobFilter filter, {
    int? radiusKm,
    required void Function(JobFilterCount? soFar) onWait,
    required bool Function() isCurrent,
  }) async {
    final list = _listFor(filter, radiusKm);
    final own = JobFilterMatcher.localOnlyFilter(filter);
    var found = 0;
    var read = 0;
    while (true) {
      for (; read < list.jobs.length; read++) {
        if (found >= plenty && list.hasMore) break;
        if (!await _keepsUp(read, isCurrent)) return null;
        if (JobFilterMatcher.matches(list.jobs[read], own)) found++;
      }
      if (!list.hasMore) break;
      if (found >= plenty) {
        return const JobFilterCount(plenty, isAtLeast: true);
      }
      if (list.pages == _mostPages) {
        return found == 0 ? null : JobFilterCount(found, isAtLeast: true);
      }
      onWait(found == 0 ? null : JobFilterCount.soFar(found));
      if (list.pages == 0) {
        await Future<void>.delayed(_settling);
        if (!isCurrent()) return null;
        // An earlier pick may have asked for the first page, and got it.
        if (list.pages > 0) continue;
      }
      final isLoaded = await list.loadMore(
        (cursor) => Get.find<ApiClient>().getJobPostings(
          bookmarked: isBookmarks,
          cursor: cursor,
          size: _pageSize,
          searchKeyword: searchKeyword,
          workRegions: filter.workRegions.toList(growable: false),
          employmentTypes: filter.employmentTypes.toList(growable: false),
          origin: origin,
          radiusKm: origin == null ? null : radiusKm,
        ),
      );
      if (!isLoaded || !isCurrent()) return null;
    }
    if (found > 0) return JobFilterCount(found);

    ({JobFilterPart part, int postings})? wayOut;
    for (final part in JobFilterPart.values) {
      final eased = part.liftedFrom(own);
      if (eased == own) continue;
      var postings = 0;
      for (final (index, job) in list.jobs.indexed) {
        if (!await _keepsUp(index, isCurrent)) return null;
        if (JobFilterMatcher.matches(job, eased)) postings++;
      }
      if (postings > (wayOut?.postings ?? 0)) {
        wayOut = (part: part, postings: postings);
      }
    }
    return JobFilterCount(0, wayOut: wayOut);
  }

  /// Lets the screen draw between postings, which take a while to read.
  static Future<bool> _keepsUp(int read, bool Function() isCurrent) async {
    if (read == 0 || read % JobListing.perFrame != 0) return true;
    await Future<void>.delayed(Duration.zero);
    return isCurrent();
  }

  _LoadedPostings _listFor(JobFilter filter, int? radiusKm) {
    final key = [
      [for (final region in filter.workRegions) region.name]..sort(),
      [for (final type in filter.employmentTypes) type.name]..sort(),
      radiusKm,
    ].join('|');
    // The one asked for last is the last to go.
    final list = _lists.remove(key) ?? _LoadedPostings(_postings);
    _lists[key] = list;
    if (_lists.length > _keptLists) _lists.remove(_lists.keys.first);
    return list;
  }
}

class _LoadedPostings {
  _LoadedPostings(this._known);

  /// Every posting loaded so far, for any list, by its id.
  final Map<int, JobPosting> _known;
  final jobs = <JobPosting>[];
  int pages = 0;
  bool hasMore = true;
  String? _cursor;
  Future<bool>? _loading;

  /// Whether the next page came. Asked again meanwhile, it is the same page.
  Future<bool> loadMore(
    Future<RequestResult<JobPostingsResponse>> Function(String? cursor) request,
  ) => _loading ??= _load(request).whenComplete(() => _loading = null);

  Future<bool> _load(
    Future<RequestResult<JobPostingsResponse>> Function(String? cursor) request,
  ) async {
    final RequestResult<JobPostingsResponse> result;
    try {
      result = await request(_cursor);
    } catch (_) {
      // The list shows what went wrong. Here only the number is missing.
      return false;
    }
    if (result is! RequestSuccess<JobPostingsResponse>) return false;
    final JobPostingsResponse(:jobs, :pageInfo) = result.data;
    this.jobs.addAll([for (final job in jobs) _known[job.id] ??= job]);
    pages++;
    hasMore = pageInfo.hasNext && pageInfo.nextCursor != _cursor;
    _cursor = pageInfo.nextCursor;
    return true;
  }
}
