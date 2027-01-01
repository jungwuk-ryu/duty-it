import 'package:duty_it/app/core/decor/patient_words.dart';
import 'package:duty_it/app/core/diary/diary_page.dart';
import 'package:duty_it/app/core/documents/form_paper.dart';
import 'package:duty_it/app/core/duty/duty_words.dart';
import 'package:flutter/foundation.dart';

/// What a school asks a student to fill in for a day of practice.
enum FormCell {
  date('날짜', lines: 1),
  place('실습지', lines: 1),
  text('오늘 한 일', lines: 4),
  learned('배운 것', lines: 4),
  next('느낀 점', lines: 3);

  const FormCell(this.label, {required this.lines});

  /// What it is called until somebody calls it something else.
  final String label;

  /// The room it takes, for whoever wants to add something by hand.
  final int lines;

  /// What stands in it for [page].
  String wordsOf(DiaryPage page) => switch (this) {
    date => '${page.day.year}년 ${DutyWords.dateWithWeekday(page.day)}',
    place => page.place,
    text => page.answerTo(DiaryQuestion.text),
    learned => page.answerTo(DiaryQuestion.learned),
    next => page.answerTo(DiaryQuestion.next),
  }.trim();

  /// Those in which patients may come up.
  static const answers = [text, learned, next];
}

/// How much is handed in at once.
enum FormReach { page, practice, month }

/// How a student hands in what they wrote: only the words, in cells that are
/// called what the school calls them.
@immutable
class PracticeForm {
  const PracticeForm({this.title, this.owner = '', this.names = const {}});

  /// Whatever cannot be read is as it was in the beginning.
  factory PracticeForm.fromValue(Object? value) {
    if (value is! Map<String, dynamic>) return const PracticeForm();
    String? text(Object? value) => value is String ? value : null;
    final names = value['names'];
    return PracticeForm(
      title: text(value['title']),
      owner: text(value['owner']) ?? '',
      names: {
        if (names is Map<String, dynamic>)
          for (final cell in FormCell.values) cell: ?text(names[cell.name]),
      },
    );
  }

  static const firstTitle = '실습 일지';

  static const maxTitle = 40;
  static const maxOwner = 40;
  static const maxName = 20;

  /// As it was typed; null as long as nobody changed it.
  final String? title;

  /// Whose it is, in whatever words the school wants that.
  final String owner;

  /// What the cells are called, as it was typed, where somebody changed that.
  final Map<FormCell, String> names;

  Map<String, dynamic> get value => {
    'title': ?title,
    'owner': owner,
    'names': {
      for (final MapEntry(key: cell, value: name) in names.entries)
        cell.name: name,
    },
  };

  String get heading => _or(title, firstTitle);

  String nameOf(FormCell cell) => _or(names[cell], cell.label);

  static String _or(String? text, String other) =>
      text == null || text.trim().isEmpty ? other : text.trim();

  /// Whether anything is called other than in the beginning.
  bool get isRenamed =>
      heading != firstTitle ||
      FormCell.values.any((cell) => nameOf(cell) != cell.label);

  PracticeForm titled(String title) =>
      PracticeForm(title: title, owner: owner, names: names);

  PracticeForm ownedBy(String owner) =>
      PracticeForm(title: title, owner: owner, names: names);

  PracticeForm calling(FormCell cell, String name) =>
      PracticeForm(title: title, owner: owner, names: {...names, cell: name});

  /// Everything is called what it was in the beginning. Whose it is stays.
  PracticeForm get unnamed => PracticeForm(owner: owner);

  // ---------- What goes into it ----------

  /// Longer breaks than this end a practice, even if the next one is at the
  /// same place.
  static const _longestBreak = 21;

  /// What can be handed in with [page], out of [all] that a student wrote: that
  /// one, what was written at the same place around it, and its month. Those
  /// that would bring nothing new are left out. The first day comes first.
  static Map<FormReach, List<DiaryPage>> reachesFrom(
    DiaryPage page,
    Iterable<DiaryPage> all,
  ) {
    final written = [
      for (final each in all)
        if (each.hasWords && each.day != page.day) each,
      page,
    ]..sort((a, b) => a.day.compareTo(b.day));
    final practice = _practiceAround(page, written);
    final month = [
      for (final each in written)
        if (each.day.year == page.day.year && each.day.month == page.day.month)
          each,
    ];
    return {
      FormReach.page: [page],
      if (practice.length > 1) FormReach.practice: practice,
      if (month.length > 1 && !listEquals(month, practice))
        FormReach.month: month,
    };
  }

  static List<DiaryPage> _practiceAround(
    DiaryPage page,
    List<DiaryPage> written,
  ) {
    String nameOf(DiaryPage page) => page.place.replaceAll(RegExp(r'\s'), '');
    final name = nameOf(page);
    if (name.isEmpty) return const [];
    var first = written.indexOf(page);
    var last = first;
    bool belongTogether(DiaryPage before, DiaryPage after) =>
        nameOf(before) == nameOf(after) &&
        after.day.difference(before.day).inDays <= _longestBreak;
    while (first > 0 && belongTogether(written[first - 1], written[first])) {
      first--;
    }
    while (last < written.length - 1 &&
        belongTogether(written[last], written[last + 1])) {
      last++;
    }
    return written.sublist(first, last + 1);
  }

  /// What in [pages] could tell who a patient is.
  static PatientWords patientsIn(Iterable<DiaryPage> pages) => PatientWords.of(
    [
      for (final page in pages)
        for (final cell in FormCell.answers) cell.wordsOf(page),
      // Nothing is to be found half in one and half in the other.
    ].join('\n|\n'),
  );

  /// What stands in [cell] for [page]; without anything that could tell who a
  /// patient is, if that [isCovered].
  static String wordsIn(
    FormCell cell,
    DiaryPage page, {
    required bool isCovered,
  }) {
    final words = cell.wordsOf(page);
    return isCovered && FormCell.answers.contains(cell)
        ? PatientWords.of(words).covered
        : words;
  }

  FormPaper filledWith(Iterable<DiaryPage> pages, {required bool isCovered}) =>
      FormPaper(
        title: heading,
        owner: owner.trim(),
        tables: [
          for (final page in pages)
            [
              for (final cell in FormCell.values)
                (
                  label: nameOf(cell),
                  text: wordsIn(cell, page, isCovered: isCovered),
                  lines: cell.lines,
                ),
            ],
        ],
      );

  /// What the file with [pages] is called.
  String fileNameFor(List<DiaryPage> pages) {
    final from = pages.first.day;
    final to = pages.last.day;
    final days = from == to
        ? DutyWords.date(from)
        : DutyWords.span(from, to, withMonth: true);
    // Not every system takes these in a name.
    final name = heading.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), ' ').trim();
    return '${_or(name, firstTitle)} ${from.year}년 $days';
  }

  @override
  bool operator ==(Object other) =>
      other is PracticeForm &&
      other.title == title &&
      other.owner == owner &&
      mapEquals(other.names, names);

  @override
  int get hashCode => Object.hash(title, owner, names.length);
}
