import 'dart:async';
import 'dart:io';

import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/candidacy_standing.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/event_time.dart';
import 'package:duty_it/app/core/utils/job_listing.dart';
import 'package:duty_it/app/services/auth/auth_service.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

/// The jobs somebody applies for, each with the days that follow.
///
/// They are records of the duty space: here at once, with or without an
/// account, and on its other phones as well. What is not among the records
/// stays on this phone alone: what the postings say, to still be told of once
/// they are gone, and the numbers to look the results up by.
class CandidacyBook extends GetxService with WidgetsBindingObserver {
  CandidacyBook({
    required this._store,
    required this._api,
    required this._isOffered,
    required this._currentUid,
    this._now = DateTime.now,
  });

  factory CandidacyBook.firebase(DutyStore store) => CandidacyBook(
    store: store,
    api: Get.find<ApiClient>(),
    isOffered: () => Get.find<AuthService>().listsDevices,
    currentUid: () => FirebaseAuth.instance.currentUser?.uid,
  );

  static CandidacyBook? get current =>
      Get.isRegistered<CandidacyBook>() ? Get.find<CandidacyBook>() : null;

  final DutyStore _store;
  final ApiClient _api;

  /// Whether the server keeps records, and so follows the postings itself.
  final bool Function() _isOffered;
  final String? Function() _currentUid;
  final DateTime Function() _now;

  LocalBox get _box => _store.box;

  static const _postingPrefix = 'local/posting/';
  static const _numberPrefix = 'local/examNumber/';

  /// How long what a posting said is good for: with an account, which has the
  /// server look after them, and without one, where each is asked for by itself.
  static const _listFreshFor = Duration(hours: 6);
  static const _freshFor = Duration(hours: 20);

  /// All of it by the ids of the postings.
  final candidacies = Rx<Map<int, Candidacy>>(const {});
  final postings = Rx<Map<int, JobPosting>>(const {});
  final examNumbers = Rx<Map<int, String>>(const {});

  /// Hears of postings whose days this phone found changed. With an account,
  /// the server tells of them.
  void Function(List<int> postings)? onNews;

  final _keptAt = <int, DateTime>{};

  /// Postings nobody can tell anything of, not asked for again until the app
  /// starts anew.
  final _unknown = <int>{};

  /// The server keeps records, and still has no list of the postings.
  bool _hasNoList = false;
  Future<void>? _checking;
  Worker? _changes;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _recall();
    _read();
    _changes = ever(_store.revision, (_) => _read());
  }

  @override
  void onReady() {
    super.onReady();
    if (!isClosed) unawaited(check());
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes?.dispose();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(check());
  }

  DateTime get today => AppUtils.calendarDay(_now().toUtc().seoulWallTime);

  // ---------- What there is ----------

  void _read() {
    final next = {
      for (final MapEntry(:key, :value)
          in _store.records.valuesOf(DutyCollection.applications).entries)
        if (int.tryParse(key) case final id?)
          id: Candidacy.fromValue(id, value),
    };
    // Every duty painted comes by here too.
    if (!mapEquals(candidacies.value, next)) {
      candidacies.value = next;
      if (next.keys.any(_isUnread)) unawaited(check());
    }
    _readNumbers();
  }

  bool _isUnread(int id) =>
      !postings.value.containsKey(id) && !_unknown.contains(id);

  /// Where applications stand on [today], what comes first in front.
  List<CandidacyStanding> standingsOn(DateTime today) => [
    for (final candidacy in candidacies.value.values)
      standingOf(candidacy, today),
  ]..sort(CandidacyStanding.compare);

  /// [posting] is looked at in place of what is kept of it here.
  CandidacyStanding standingOf(
    Candidacy candidacy,
    DateTime today, {
    JobPosting? posting,
  }) => CandidacyStanding(
    candidacy,
    today: today,
    deadline: _lastDayOf(posting ?? postings.value[candidacy.postingId]),
  );

  /// The last day to apply, where the posting names one.
  DateTime? deadlineOf(int id) => _lastDayOf(postings.value[id]);

  static DateTime? _lastDayOf(JobPosting? posting) =>
      switch (posting?.deadline) {
        final deadline? => AppUtils.calendarDay(deadline.seoulWallTime),
        null => null,
      };

  /// Who hires, or what else is known of the posting.
  String nameOf(int id) {
    final posting = postings.value[id];
    if (posting == null) return '지원한 곳';
    final listing = JobListing.of(posting);
    return listing.employer.isEmpty ? listing.title : listing.employer;
  }

  /// What the posting is called beside who hires, where that is not all there
  /// is to it.
  String? titleOf(int id) {
    final posting = postings.value[id];
    if (posting == null) return null;
    final title = JobListing.of(posting).title;
    return title.isEmpty || title == nameOf(id) ? null : title;
  }

  /// The same in a few letters, for a mark in the month: `가나대`.
  /// Empty where only the posting's title is known.
  String shortNameOf(int id) {
    final posting = postings.value[id];
    final name = posting == null ? '' : JobListing.of(posting).employer;
    // 가나대학교 다라병원 is known as 다라병원.
    final words = name.replaceFirst(RegExp(r'\s*\(.*$'), '').split(' ');
    final place = words.lastWhere(
      RegExp(r'^(?!부속|부설).+(병원|의원)$').hasMatch,
      orElse: () => words.first,
    );
    final short = place.replaceFirst(
      RegExp(r'학교(병원)?$|(종합|요양|재활|어린이|아동|여성)?병원$|의원$'),
      '',
    );
    // 차병원 would not be known by the rest.
    return short.length < 2 ? place : short;
  }

  // ---------- Edits ----------

  /// Puts [posting] on the list with the days it tells of. One that is there
  /// already is only marked as applied for.
  void add(JobPosting posting, {required bool hasApplied}) {
    final id = posting.id;
    _keep(posting);
    final before = candidacies.value[id];
    if (before != null) {
      if (hasApplied) setApplied(id, true);
      return;
    }
    final candidacy = Candidacy(
      postingId: id,
      appliedOn: hasApplied ? _dayOfApplying(id) : null,
      schedule: posting.selectionSchedule ?? SelectionSchedule.none,
    );
    _create(candidacy, chosen: const {'appliedOn'});
  }

  void setApplied(int id, bool hasApplied) {
    final candidacy = candidacies.value[id];
    if (candidacy == null || candidacy.hasApplied == hasApplied) return;
    save(
      candidacy.copyWith(
        appliedOn: () => hasApplied ? _dayOfApplying(id) : null,
      ),
    );
  }

  /// Today, or the last day there was to apply on once that has gone.
  DateTime _dayOfApplying(int id) {
    final today = this.today;
    final deadline = deadlineOf(id);
    return deadline != null && deadline.isBefore(today) ? deadline : today;
  }

  void _create(Candidacy candidacy, {Set<String>? chosen}) =>
      _store.edit((records) {
        records.create(
          DutyCollection.applications,
          '${candidacy.postingId}',
          candidacy.toValue(),
          chosen: chosen,
        );
        return true;
      });

  /// Has [candidacy] in place of what was there of it.
  void save(Candidacy candidacy) {
    if (!candidacies.value.containsKey(candidacy.postingId)) return;
    _store.edit(
      (records) => records.edit(
        DutyCollection.applications,
        '${candidacy.postingId}',
        candidacy.toValue(),
        initial: const {},
      ),
    );
  }

  /// Takes [id] off the list. Calling what comes back puts it there again.
  VoidCallback remove(int id) {
    final candidacy = candidacies.value[id];
    if (candidacy == null) return () {};
    final number = examNumbers.value[id];
    _store.edit((records) {
      records.delete(DutyCollection.applications, '$id');
      return true;
    });
    if (number != null) saveExamNumber(id, '');
    return () {
      _create(candidacy);
      if (number != null) saveExamNumber(id, number);
    };
  }

  void saveExamNumber(int id, String number) {
    final key = '$_numberPrefix$id';
    final trimmed = number.trim();
    if (trimmed.isEmpty) {
      if (!_box.hasData(key)) return;
      _box.removeInMemory(key);
    } else {
      _box.writeInMemory(key, {'n': trimmed, 'o': _store.records.owner});
    }
    unawaited(_box.save().catchError((_) {}));
    _readNumbers();
  }

  /// A number is for the account it was written down with. One from before
  /// there was any goes along with the first.
  void _readNumbers() {
    final owner = _store.records.owner;
    final next = <int, String>{};
    for (final (key, id) in _idsUnder(_numberPrefix)) {
      final kept = _box.read<Map<String, dynamic>>(key);
      if (kept?['n'] case final String number) {
        final its = kept!['o'] as String?;
        if (its != null && owner != null && its != owner) continue;
        if (its == null && owner != null) {
          _box.writeInMemory(key, {'n': number, 'o': owner});
        }
        next[id] = number;
      }
    }
    if (!mapEquals(examNumbers.value, next)) examNumbers.value = next;
  }

  List<(String key, int id)> _idsUnder(String prefix) => [
    for (final key in _box.keys)
      if (key.startsWith(prefix))
        if (int.tryParse(key.substring(prefix.length)) case final id?)
          (key, id),
  ];

  // ---------- What the postings say ----------

  /// Whoever took something off the list before has had their time to change
  /// their mind, so what is left of it goes.
  void _recall() {
    final listed = _store.records.valuesOf(DutyCollection.applications).keys;
    for (final (key, id) in _idsUnder(_numberPrefix)) {
      final its = _box.read<Map<String, dynamic>>(key)?['o'];
      if (!listed.contains('$id') &&
          (its == null || its == _store.records.owner)) {
        _box.removeInMemory(key);
      }
    }
    final kept = <int, JobPosting>{};
    for (final (key, id) in _idsUnder(_postingPrefix)) {
      if (!listed.contains('$id')) {
        _box.removeInMemory(key);
        continue;
      }
      if (_box.read<Map<String, dynamic>>(key) case {
        'at': final int at,
        'posting': final Map<String, dynamic> posting,
      }) {
        try {
          kept[id] = JobPosting.fromJson(posting);
          _keptAt[id] = DateTime.fromMillisecondsSinceEpoch(at);
        } catch (_) {
          // Written by another version. The server is asked again.
        }
      }
    }
    postings.value = kept;
  }

  void _keep(JobPosting posting) {
    final kept = _summary(posting, before: postings.value[posting.id]);
    final at = _now();
    _keptAt[posting.id] = at;
    if (postings.value[posting.id] != kept) {
      postings.value = {...postings.value, posting.id: kept};
    }
    final json = kept.toJson()
      ..removeWhere(
        (_, value) =>
            value == null || value == '' || value is List && value.isEmpty,
      );
    unawaited(
      _box
          .write('$_postingPrefix${posting.id}', {
            'at': at.millisecondsSinceEpoch,
            'posting': json,
          })
          .catchError((_) {}),
    );
  }

  /// Who hires, until when, where it says so, and the days it names. A day it
  /// no longer names may only not have been read, so that stays.
  static JobPosting _summary(JobPosting posting, {JobPosting? before}) {
    final deadline = posting.deadline;
    return JobPosting(
      id: posting.id,
      sourceType: posting.sourceType,
      wantedAuthNo: posting.wantedAuthNo,
      isActive: posting.isActive,
      title: posting.title,
      companyName: posting.companyName,
      postingUrl: posting.postingUrl,
      expiresAt: deadline,
      closeType: switch (posting.closing) {
        // Not everything that tells of a posting tells how it ends.
        JobCloseType.unknown when before != null && before.deadline == null =>
          before.closeType,
        final closing => closing,
      },
      selectionSchedule: (posting.selectionSchedule ?? SelectionSchedule.none)
          .or(before?.selectionSchedule ?? SelectionSchedule.none),
      checkedAt: posting.checkedAt,
    );
  }

  /// Whether the server would look after the postings of an account: it goes
  /// along with days that change, and tells of what comes.
  bool get offersCare => _isOffered() && !_hasNoList;

  /// Whether it does.
  bool get isLookedAfter => _currentUid() != null && offersCare;

  /// Takes what [posting] says now. Where nobody else follows it, this phone
  /// goes along with days that changed.
  void learn(JobPosting posting) {
    final id = posting.id;
    final before = postings.value[id]?.selectionSchedule;
    final candidacy = candidacies.value[id];
    if (candidacy == null) return;
    _keep(posting);
    final now = posting.selectionSchedule;
    if (now == null || isLookedAfter) return;
    final next = candidacy.following(
      now,
      before: before ?? SelectionSchedule.none,
    );
    if (next == candidacy) return;
    save(next);
    _news.add(id);
    if (_checking == null) _tell();
  }

  final _news = <int>{};

  void _tell() {
    final news = _news.toList();
    _news.clear();
    if (news.isNotEmpty) onNews?.call(news);
  }

  /// Asks again for what is not known of the postings, or only from a while
  /// ago. Calls made meanwhile share the answer.
  Future<void> check() => _checking ??= _check().whenComplete(() {
    _checking = null;
    _tell();
  });

  Future<void> _check() async {
    // Whoever is just being shown the list goes first.
    await null;
    final uid = _currentUid();
    if (isLookedAfter && candidacies.value.keys.any(_isOld(_listFreshFor))) {
      final answer = await _api.getAppliedPostings();
      if (isClosed || _currentUid() != uid) return;
      switch (answer) {
        case RequestSuccess(:final data):
          _keepListed(data);
        case RequestFail(:final response)
            when response?.statusCode == HttpStatus.notFound ||
                response?.statusCode == HttpStatus.methodNotAllowed:
          _hasNoList = true;
        case RequestFail():
          return;
      }
    }
    final today = this.today;
    final isOld = isLookedAfter ? _isUnread : _isOld(_freshFor);
    for (final id in [...candidacies.value.keys.where(isOld)]) {
      final candidacy = candidacies.value[id];
      if (candidacy == null || _isSettled(candidacy, today)) continue;
      final answer = await _api.getJobPostingDetail(id);
      if (isClosed || _currentUid() != uid) return;
      switch (answer) {
        case RequestSuccess(:final data):
          learn(data);
        case RequestFail(:final response)
            when response?.statusCode == HttpStatus.notFound:
          _takenDown(id);
        case RequestFail():
          return;
      }
    }
  }

  bool Function(int id) _isOld(Duration freshFor) => (id) {
    if (_unknown.contains(id)) return false;
    final at = _keptAt[id];
    return at == null || _now().difference(at).abs() >= freshFor;
  };

  /// Whether nothing the posting may still say would matter.
  bool _isSettled(Candidacy candidacy, DateTime today) {
    final posting = postings.value[candidacy.postingId];
    if (posting == null) return false;
    return !posting.isActive || standingOf(candidacy, today).isDone;
  }

  void _keepListed(List<JobPosting> listed) {
    final told = {for (final posting in listed) posting.id};
    listed.forEach(_keep);
    for (final id in candidacies.value.keys) {
      if (told.contains(id) || !postings.value.containsKey(id)) continue;
      // One the account knows of, and the server no longer has.
      final record = _store.records.find(DutyCollection.applications, '$id');
      if (record != null && record.unsent.isEmpty) _takenDown(id);
    }
  }

  void _takenDown(int id) {
    final posting = postings.value[id];
    if (posting == null) {
      _unknown.add(id);
    } else {
      _keep(posting.copyWith(isActive: false, checkedAt: null));
    }
  }
}
