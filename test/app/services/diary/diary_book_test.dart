import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/diary/practice_form.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/storage/local_box.dart';
import 'package:duty_it/app/services/diary/diary_book.dart';
import 'package:duty_it/app/services/diary/diary_photos.dart';
import 'package:duty_it/app/services/duty/duty_store.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/duty_rosters.dart';
import '../../../helpers/memory_box.dart';
import '../../../helpers/own_pictures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryStorage storage;
  late MemoryPictures files;
  late DutyStore store;
  late DiaryBook book;

  /// An instant; Korea is nine hours ahead.
  var now = DateTime.utc(2026, 12, 17, 15, 26);

  Future<void> open() async {
    book = DiaryBook(
      store: store,
      box: LocalBox.open(storage),
      photos: DiaryPhotos(files: files),
      now: () => now,
    )..onInit();
    await pumpEventQueue();
  }

  setUp(() async {
    storage = MemoryStorage();
    files = MemoryPictures();
    now = DateTime.utc(2026, 12, 17, 15, 26);
    final box = LocalBox.open(MemoryStorage());
    await box.initStorage;
    store = DutyStore(box: box)
      ..onInit()
      ..saveSettings(const DutySpaceSettings(role: DutyRole.nurse));
    await open();
  });

  tearDown(() {
    book.onClose();
    store.onClose();
  });

  DiaryDay nurse(String iso) => (role: DiaryRole.nurse, day: dutyDate(iso));
  DiaryDay student(String iso) => (role: DiaryRole.student, day: dutyDate(iso));
  void fill(String first, String ids) => store.setDuties({
    for (final MapEntry(key: day, :value) in dutyRoster(
      first,
      ids,
    ).days.entries)
      day: value.typeId,
  });
  List<String> days(Iterable<DateTime> days) => [
    for (final day in days) '${day.month}/${day.day}',
  ];

  test('has everything back after the app was closed', () async {
    book.edit(nurse('2026-12-17'), {'text': '첫 야간', 'mood': 'tired'});
    book.edit(student('2025-05-02'), {'text': '활력징후 재기'});
    await pumpEventQueue();
    book.onClose();
    await open();

    expect(book.isReadable.value, isTrue);
    expect(book.pages.value, hasLength(2));
    final page = book.find(nurse('2026-12-17'))!;
    expect(page.answerTo(DiaryQuestion.text), '첫 야간');
    expect(page.mood, DiaryMood.tired);
    expect(page.writtenAt, DateTime.utc(2026, 12, 18, 0, 26));
  });

  test('does not keep a page with nothing on it', () async {
    final at = nurse('2026-12-17');
    book.edit(at, {'text': ''});
    expect(book.pages.value, isEmpty);

    book.edit(at, {'mood': 'good'});
    expect(book.pages.value, hasLength(1));
    book.edit(at, {'mood': null});
    expect(book.pages.value, isEmpty);
    await pumpEventQueue();
    expect(storage.saved, isEmpty);
  });

  test('tells nobody of an edit that changes nothing', () {
    final at = nurse('2026-12-17');
    book.edit(at, {'text': '첫 야간'});
    final before = book.pages.value;
    book.edit(at, {'text': '첫 야간'});
    expect(book.pages.value, same(before));
  });

  test('shows the pages of what somebody is now', () {
    expect(book.role, DiaryRole.nurse);
    store.saveSettings(const DutySpaceSettings(role: DutyRole.student));
    expect(book.role, DiaryRole.student);
    store.saveSettings(const DutySpaceSettings(role: DutyRole.waiting));
    expect(book.role, isNull);
  });

  test('offers nothing where the pages could not be read', () async {
    book
      ..edit(nurse('2026-12-17'), {'text': '첫 야간'})
      ..onClose();
    await pumpEventQueue();
    storage.isReadable = false;
    await open();
    expect(book.isReadable.value, isFalse);
    expect(book.role, isNull);
    // What is on the disk stays there.
    expect(storage.saved, hasLength(1));
  });

  test('lists the pages of a month with the last day first', () {
    for (final iso in [
      '2026-11-30',
      '2026-12-02',
      '2026-12-17',
      '2027-12-01',
    ]) {
      book.edit(nurse(iso), {'text': iso});
    }
    book.edit(student('2026-12-05'), {'text': '실습'});
    expect(
      days(
        book
            .pagesOf(DiaryRole.nurse, month: DateTime.utc(2026, 12))
            .map((page) => page.day),
      ),
      ['12/17', '12/2'],
    );
    expect(book.pagesOf(DiaryRole.nurse), hasLength(4));
  });

  test('has a page for every duty that is over', () {
    // A night that ends on the morning of the 18th.
    fill('2026-12-14', 'D O E N O D');
    final during = dutyTime('2026-12-18 06:30');
    expect(days(book.daysOf(DiaryRole.nurse, now: during)), ['12/14', '12/16']);
    expect(book.lastDuty(during)!.day, dutyDate('2026-12-16'));
    expect(book.atHand(DiaryRole.nurse, now: during), nurse('2026-12-16'));

    final after = dutyTime('2026-12-18 07:00');
    expect(days(book.daysOf(DiaryRole.nurse, now: after)), [
      '12/14',
      '12/16',
      '12/17',
    ]);
    expect(book.atHand(DiaryRole.nurse, now: after), nurse('2026-12-17'));
    // That of a day off is to be written as well, but nobody expects one.
    expect(book.isDue(nurse('2026-12-15'), now: after), isTrue);
    expect(book.isDue(nurse('2026-12-19'), now: after), isFalse);
    book.edit(nurse('2026-12-15'), {'text': '푹 쉬었다'});
    expect(days(book.daysOf(DiaryRole.nurse, now: after)), [
      '12/14',
      '12/15',
      '12/16',
      '12/17',
    ]);
  });

  test('has the page of today at hand before the first duty is over', () {
    final now = dutyTime('2026-12-14 09:00');
    expect(book.atHand(DiaryRole.nurse, now: now), nurse('2026-12-14'));
    fill('2026-12-14', 'D D');
    expect(book.atHand(DiaryRole.nurse, now: now), nurse('2026-12-14'));
    fill('2026-12-10', 'D');
    expect(book.atHand(DiaryRole.nurse, now: now), nurse('2026-12-10'));
    expect(book.atHand(DiaryRole.student, now: now), student('2026-12-14'));
  });

  test('has a page for today and those written for a student', () {
    book.edit(student('2026-11-25'), {'text': '활력징후 재기'});
    final now = dutyTime('2026-12-08 21:00');
    expect(days(book.daysOf(DiaryRole.student, now: now)), ['11/25', '12/8']);
    expect(book.isDue(student('2026-12-08'), now: now), isTrue);
    expect(book.isDue(student('2026-12-01'), now: now), isTrue);
    expect(book.isDue(student('2026-12-09'), now: now), isFalse);
  });

  test('goes on at the place of the practice before', () {
    String placeOn(String iso) => book.find(student(iso))!.place;
    book
      ..edit(student('2026-11-20'), {'text': '가'})
      ..edit(student('2026-11-23'), {'place': '성인간호 · 72병동'})
      ..edit(student('2026-11-30'), {'text': '다', 'place': '아동간호 · 81병동'});
    expect(placeOn('2026-11-20'), '');
    expect(book.placeBefore(dutyDate('2026-11-23')), '');
    expect(book.placeBefore(dutyDate('2026-11-26')), '성인간호 · 72병동');
    expect(book.placeBefore(dutyDate('2026-12-01')), '아동간호 · 81병동');

    // Not before there is something to say about the day.
    book.edit(student('2026-12-01'), {'paper': 'dot'});
    expect(placeOn('2026-12-01'), '');
    book.edit(student('2026-12-01'), {'mood': 'good'});
    expect(placeOn('2026-12-01'), '아동간호 · 81병동');
    // Somebody who takes it off means it.
    book
      ..edit(student('2026-12-01'), {'place': ''})
      ..edit(student('2026-12-01'), {'text': '라'});
    expect(placeOn('2026-12-01'), '');
  });

  test('remembers what the school calls things', () async {
    final form = const PracticeForm()
        .titled('아동간호학 실습')
        .calling(FormCell.text, '실습 내용');
    book.keepForm(form);
    expect(book.form.value, form);
    await pumpEventQueue();
    book.onClose();
    await open();
    expect(book.form.value, form);
    // It is no page.
    expect(book.pages.value, isEmpty);
  });

  test('throws a page away, and has it back as it was', () async {
    final at = nurse('2026-12-17');
    book.edit(at, {'text': '첫 야간'});
    final page = book.find(at)!;
    book.remove(at);
    expect(book.find(at), isNull);
    await pumpEventQueue();
    expect(storage.saved, isEmpty);

    now = now.add(const Duration(hours: 5));
    book.put(page);
    expect(book.find(at)!.writtenAt, page.writtenAt);
    await pumpEventQueue();
    expect(storage.saved, hasLength(1));
  });

  test('keeps the photos of its pages and no others', () async {
    final file = ownPicture(0x3366CC);
    final hash = await book.photos.keep(file);
    final other = await book.photos.keep(ownPicture(0xCC6633));
    book.edit(nurse('2026-12-17'), {'photo': hash});
    expect(book.photos.find(hash)!.width, 24);
    await pumpEventQueue();
    book.onClose();
    await open();

    expect(files.files.keys, [hash]);
    expect(files.kept, isNot(contains(other)));
    expect(book.photos.find(hash), isNull);
    var shown = 0;
    book.photos.revision.listen((_) => shown++);
    for (var i = 0; i < 100 && shown == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(book.photos.find(hash)!.height, 30);
  });
}
