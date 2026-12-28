import 'package:duty_it/app/api_client.dart';
import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/enums/job_close_type.dart';
import 'package:duty_it/app/core/extensions/job_posting_x.dart';
import 'package:duty_it/app/core/models/job_posting.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/candidacy/candidacy_book.dart';
import 'package:duty_it/app/services/duty/duty_records.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import '../../../helpers/duty_account.dart';
import '../../../helpers/duty_rosters.dart';
import '../../../helpers/memory_box.dart';

const _document = SelectionStep.documentResult;
const _interview = SelectionStep.interview;

SelectionDays _on(String first, [String? last]) =>
    SelectionDays(dutyDate(first), last == null ? null : dutyDate(last));

final _schedule = SelectionSchedule({
  _document: _on('2027-01-08'),
  _interview: _on('2027-01-14', '2027-01-15'),
});

JobPosting _posting(int id, {SelectionSchedule? schedule}) => JobPosting(
  id: id,
  companyName: '학교법인 가나대학교병원',
  title: '2027년 신규 간호사 채용',
  jobCont: '긴 공고 글',
  receiptCloseDt: '2027-01-05',
  selectionSchedule: schedule ?? _schedule,
);

/// The server as far as postings go.
class _Api extends GetxService implements ApiClient {
  /// What each posting says when it is asked for by itself.
  final postings = <int, JobPosting>{};

  /// The answer to the list, null where the server has none.
  List<JobPosting>? listed;
  bool isSilent = false;
  final asked = <String>[];

  @override
  Future<RequestResult<List<JobPosting>>> getAppliedPostings() async {
    asked.add('list');
    if (isSilent) return FakeDutyApi.fail(503);
    final listed = this.listed;
    return listed == null ? FakeDutyApi.fail(404) : RequestSuccess(listed);
  }

  @override
  Future<RequestResult<JobPosting>> getJobPostingDetail(int id) async {
    asked.add('$id');
    if (isSilent) return FakeDutyApi.fail(503);
    final posting = postings[id];
    return posting == null ? FakeDutyApi.fail(404) : RequestSuccess(posting);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Phone {
  _Phone(this.api, {MemoryStorage? storage})
    : storage = storage ?? MemoryStorage();

  final _Api api;
  final MemoryStorage storage;
  String? uid;
  bool isOffered = true;

  /// Korea's wall clock.
  DateTime now = dutyTime('2026-12-29 12:00');
  final news = <List<int>>[];

  late DutyStore store;
  late CandidacyBook book;

  /// Opens the app, and has it look at the server.
  Future<void> open() async {
    final box = LocalBox.open(storage);
    await box.initStorage;
    DateTime clock() => now.subtract(const Duration(hours: 9));
    store = DutyStore(box: box, now: clock)..onInit();
    book =
        CandidacyBook(
            store: store,
            api: api,
            isOffered: () => isOffered,
            currentUid: () => uid,
            now: clock,
          )
          ..onInit()
          ..onNews = news.add;
    await book.check();
    await settle();
  }

  Future<void> close() async {
    await settle();
    book.onClose();
  }

  static Future<void> settle() async {
    for (var i = 0; i < 50; i++) {
      await null;
    }
  }

  Candidacy? of(int id) => book.candidacies.value[id];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  late _Phone phone;

  setUp(() async {
    api = _Api();
    phone = _Phone(api);
    await phone.open();
    addTearDown(() => phone.book.onClose());
  });

  group('a job put on the list', () {
    test('has the days the posting tells of', () {
      phone.book.add(_posting(7), hasApplied: true);
      final candidacy = phone.of(7)!;
      expect(candidacy.appliedOn, dutyDate('2026-12-29'));
      expect(candidacy.schedule, _schedule);
      expect(candidacy.own, isEmpty);
      expect(phone.book.nameOf(7), '가나대학교병원');
      expect(phone.book.deadlineOf(7), dutyDate('2027-01-05'));
    });

    test('only says of itself that somebody applied', () {
      phone.book.add(_posting(7), hasApplied: false);
      expect(phone.of(7)!.hasApplied, isFalse);
      expect(
        phone.store.records.find(DutyCollection.applications, '7')!.unsent,
        {'appliedOn'},
      );
    });

    test('is not put there twice', () {
      phone.book.add(_posting(7), hasApplied: false);
      phone.book.save(phone.of(7)!.on(_interview, null, isOwn: true));
      phone.book.add(_posting(7), hasApplied: true);
      expect(phone.of(7)!.hasApplied, isTrue);
      expect(phone.of(7)!.sourceOf(_interview), DaysSource.cleared);
      phone.now = dutyTime('2026-12-31 12:00');
      phone.book.add(_posting(7), hasApplied: true);
      expect(phone.of(7)!.appliedOn, dutyDate('2026-12-29'));
    });

    test('was applied for on the last day at the latest', () {
      phone.now = dutyTime('2027-01-09 12:00');
      phone.book.add(_posting(7), hasApplied: true);
      expect(phone.of(7)!.appliedOn, dutyDate('2027-01-05'));
    });

    test('is there again the next time, without the whole posting', () async {
      phone.book
        ..add(_posting(7), hasApplied: true)
        ..saveExamNumber(7, ' A-1023 ');
      await phone.close();
      final again = _Phone(api, storage: phone.storage);
      await again.open();
      addTearDown(again.book.onClose);
      expect(again.of(7), phone.of(7));
      expect(again.book.nameOf(7), '가나대학교병원');
      expect(again.book.deadlineOf(7), dutyDate('2027-01-05'));
      expect(again.book.examNumbers.value, {7: 'A-1023'});
      expect('${phone.storage.saved}', isNot(contains('긴 공고 글')));
      expect(api.asked, isEmpty, reason: 'it has just been read');
    });
  });

  group('one taken off the list', () {
    test('can be brought back whole', () {
      phone.book
        ..add(_posting(7), hasApplied: true)
        ..saveExamNumber(7, 'A-1023');
      final before = phone.of(7);
      final putBack = phone.book.remove(7);
      expect(phone.book.candidacies.value, isEmpty);
      expect(phone.book.examNumbers.value, isEmpty);
      putBack();
      expect(phone.of(7), before);
      expect(phone.book.nameOf(7), '가나대학교병원');
      expect(phone.book.examNumbers.value, {7: 'A-1023'});
    });

    test('leaves nothing on the phone in the end', () async {
      phone.book.add(_posting(7), hasApplied: true);
      phone.book.remove(7);
      await phone.close();
      final again = _Phone(api, storage: phone.storage);
      await again.open();
      addTearDown(again.book.onClose);
      again.store.saveNameLines(1);
      await _Phone.settle();
      expect(
        phone.storage.saved.keys.where((key) => key.startsWith('local/post')),
        isEmpty,
      );
    });
  });

  group('without an account', () {
    test('this phone goes along with days that change', () async {
      phone.book.add(_posting(7), hasApplied: true);
      phone.book.save(
        phone.of(7)!.on(_document, _on('2027-01-07'), isOwn: true),
      );
      final moved = _schedule
          .on(_document, _on('2027-01-10'))
          .on(_interview, _on('2027-01-18'));
      api.postings[7] = _posting(7, schedule: moved);

      phone.now = dutyTime('2026-12-30 07:00');
      await phone.book.check();
      expect(api.asked, isEmpty, reason: 'it was read the day before');
      phone.now = dutyTime('2026-12-30 12:00');
      await phone.book.check();
      expect(api.asked, ['7']);
      expect(phone.of(7)!.schedule[_document], _on('2027-01-07'));
      expect(phone.of(7)!.schedule[_interview], _on('2027-01-18'));
      expect(phone.news, [
        [7],
      ]);
      await phone.book.check();
      expect(api.asked, ['7'], reason: 'once a day will do');
    });

    test('nobody asks for what is over or gone', () async {
      phone.book.add(_posting(7), hasApplied: true);
      phone.now = dutyTime('2026-12-30 12:00');
      await phone.book.check();
      expect(api.asked, ['7']);
      expect(phone.book.postings.value[7]!.isActive, isFalse);
      expect(phone.book.nameOf(7), '가나대학교병원');
      phone.now = dutyTime('2027-01-01 12:00');
      await phone.book.check();
      expect(api.asked, ['7']);
    });

    test('a silent server changes nothing', () async {
      phone.book.add(_posting(7), hasApplied: true);
      api.isSilent = true;
      phone.now = dutyTime('2026-12-30 12:00');
      await phone.book.check();
      expect(phone.book.postings.value[7]!.isActive, isTrue);
      expect(phone.of(7)!.schedule, _schedule);
      api
        ..isSilent = false
        ..postings[7] = _posting(7);
      await phone.book.check();
      expect(api.asked, ['7', '7']);
      expect(phone.news, isEmpty);
    });
  });

  group('with an account', () {
    setUp(() => phone.uid = 'A');

    test('the server follows the postings, and tells their names', () async {
      phone.book.add(_posting(7), hasApplied: true);
      api.listed = [
        JobPosting(
          id: 7,
          companyName: '가나대학교병원',
          title: '2027년 신규 간호사 채용',
          expiresAt: DateTime(2027, 1, 6, 23, 59),
          selectionSchedule: _schedule.on(_interview, _on('2027-01-18')),
        ),
      ];
      phone.now = dutyTime('2026-12-29 19:00');
      await phone.book.check();
      expect(api.asked, ['list']);
      expect(phone.book.deadlineOf(7), dutyDate('2027-01-06'));
      expect(
        phone.of(7)!.schedule,
        _schedule,
        reason: 'the account changes that',
      );
      expect(phone.news, isEmpty);
    });

    test('one from another phone has its name asked for', () async {
      api.listed = [_posting(9)];
      phone.store.edit((records) {
        records.receive(
          DutyCollection.applications,
          '9',
          changedAt: 1,
          value: const Candidacy(postingId: 9).toValue(),
        );
        return true;
      });
      expect(phone.book.nameOf(9), '지원한 곳');
      await _Phone.settle();
      expect(phone.book.nameOf(9), '가나대학교병원');
    });

    test('a posting the server deleted keeps its name', () async {
      phone.book.add(_posting(7), hasApplied: true);
      phone.store.records
        ..startSending()
        ..finishSending(phone.store.records.startSending());
      api.listed = [];
      phone.now = dutyTime('2026-12-29 19:00');
      await phone.book.check();
      expect(phone.book.postings.value[7]!.isActive, isFalse);
      expect(phone.book.nameOf(7), '가나대학교병원');
    });

    test('a server without the list has each asked for', () async {
      phone.book.add(_posting(7), hasApplied: true);
      api.postings[7] = _posting(
        7,
        schedule: _schedule.on(_interview, _on('2027-01-18')),
      );
      phone.now = dutyTime('2026-12-30 12:00');
      await phone.book.check();
      expect(api.asked, ['list', '7']);
      expect(phone.of(7)!.schedule[_interview], _on('2027-01-18'));
      phone.now = dutyTime('2026-12-31 12:00');
      await phone.book.check();
      expect(api.asked, ['list', '7', '7']);
    });
  });

  test('how a posting ends stays known', () async {
    phone.uid = 'A';
    phone.book.add(
      const JobPosting(id: 7, title: '간호사', receiptCloseDt: '채용시까지'),
      hasApplied: false,
    );
    api.listed = const [JobPosting(id: 7, title: '간호사')];
    phone.now = dutyTime('2026-12-29 19:00');
    await phone.book.check();
    expect(phone.book.postings.value[7]!.closing, JobCloseType.onHire);
  });

  test('an exam number is for the account it was written down with', () {
    phone.book
      ..add(_posting(7), hasApplied: true)
      ..saveExamNumber(7, 'A-1023');
    phone.store.records.owner = 'A';
    phone.store.refreshFromRecords();
    expect(phone.book.examNumbers.value, {7: 'A-1023'});
    phone.store.records.owner = 'B';
    phone.store.refreshFromRecords();
    expect(phone.book.examNumbers.value, isEmpty);
    phone.store.records.owner = 'A';
    phone.store.refreshFromRecords();
    expect(phone.book.examNumbers.value, {7: 'A-1023'});
    phone.book.saveExamNumber(7, '  ');
    expect(phone.book.examNumbers.value, isEmpty);
  });
}
