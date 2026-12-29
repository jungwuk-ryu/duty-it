import 'package:duty_it/app/core/decor/decor_paper.dart';
import 'package:duty_it/app/core/duty/duty_space_settings.dart';
import 'package:duty_it/app/core/utils/app_utils.dart';
import 'package:duty_it/app/core/utils/server_value.dart';
import 'package:flutter/foundation.dart';

/// Whose diary it is. Somebody who wrote one as a student and is a nurse by now
/// has both.
enum DiaryRole {
  nurse('NURSE', '근무 일지'),
  student('STUDENT', '실습 일지');

  const DiaryRole(this.code, this.title);

  /// As it is written in a page.
  final String code;
  final String title;

  static DiaryRole? fromCode(Object? code) {
    for (final role in values) {
      if (role.code == code) return role;
    }
    return null;
  }

  /// Those who wait for their first day have neither duties nor practice.
  static DiaryRole? of(DutyRole? role) => switch (role) {
    DutyRole.nurse => nurse,
    DutyRole.student => student,
    DutyRole.waiting || null => null,
  };
}

/// Where a page is found: there is one a day.
typedef DiaryDay = ({DiaryRole role, DateTime day});

/// How a day was, in one face.
enum DiaryMood {
  good('좋았어'),
  proud('뿌듯해'),
  ok('그럭저럭'),
  tired('지쳤어'),
  sad('속상해');

  const DiaryMood(this.label);

  final String label;
}

/// What a page asks. A line to one of them is enough, and so is none.
enum DiaryQuestion {
  text,
  learned,
  next;

  String labelFor(DiaryRole role) => switch ((this, role)) {
    (text, DiaryRole.nurse) => '오늘을 한 줄로',
    (text, DiaryRole.student) => '오늘 한 일',
    (learned, DiaryRole.nurse) => '배운 것 · 다시 볼 것',
    (learned, DiaryRole.student) => '배운 것',
    (next, DiaryRole.nurse) => '다음 근무 때 할 것',
    (next, DiaryRole.student) => '느낀 점 · 다음 목표',
  };

  String hintFor(DiaryRole role) => switch ((this, role)) {
    (text, DiaryRole.nurse) => '한 줄이면 충분해요',
    (text, DiaryRole.student) => '실습에서 한 일',
    (learned, DiaryRole.nurse) => '다음에 또 꺼내 볼 것',
    (learned, DiaryRole.student) => '새로 알게 된 것',
    (next, DiaryRole.nurse) => '다음에 출근하면 할 일',
    (next, DiaryRole.student) => '다음 실습에서 해볼 것',
  };
}

/// One page of the diary. What the phone knows of the day by itself, such as
/// the hours of the duty, is not written on it.
@immutable
class DiaryPage {
  DiaryPage.blank(this.role, this.day)
    : value = {_role: role.code, _date: AppUtils.formatIsoDate(day)};

  const DiaryPage._(this.value, {required this.role, required this.day});

  /// Null for what is no page.
  static DiaryPage? fromValue(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final role = DiaryRole.fromCode(value[_role]);
    final date = value[_date];
    if (role == null || date is! String) return null;
    final day = DateTime.tryParse('${date}T00:00:00Z');
    if (day == null || AppUtils.formatIsoDate(day) != date) return null;
    return DiaryPage._(value, role: role, day: day);
  }

  static const _role = 'role';
  static const _date = 'date';
  static const placeField = 'place';
  static const moodField = 'mood';
  static const itemField = 'item';
  static const paperField = 'paper';
  static const photoField = 'photo';
  static const writtenAtField = 'writtenAt';

  /// So many letters go into an answer. Two answers that were put together may
  /// be longer.
  static const maxText = 1000;
  static const maxPlace = 40;

  /// The papers light enough to write on.
  static const papers = [
    PlainPaper.grid,
    PlainPaper.dot,
    PlainPaper.line,
    PlainPaper.kraft,
    PlainPaper.snow,
  ];

  /// As it is kept and locked. A later version of the app may have more on a
  /// page than this one knows: whatever it does not know stays as it is.
  final Map<String, dynamic> value;
  final DiaryRole role;
  final DateTime day;

  DiaryDay get at => (role: role, day: day);

  String _string(String field) => switch (value[field]) {
    final String text => text,
    _ => '',
  };

  String answerTo(DiaryQuestion question) => _string(question.name);

  /// Where a student has their practice.
  String get place => _string(placeField);

  DiaryMood? get mood {
    final name = value[moodField];
    for (final mood in DiaryMood.values) {
      if (mood.name == name) return mood;
    }
    return null;
  }

  /// The id of the item that stands on the page; null for the usual one.
  String? get item => _named(itemField);

  PlainPaper get paper => papers.firstWhere(
    (paper) => paper.code == value[paperField],
    orElse: () => papers.first,
  );

  /// What the file of the photo goes by.
  String? get photo => _named(photoField);

  String? _named(String field) => switch (_string(field)) {
    '' => null,
    final name => name,
  };

  /// Korea's wall clock at the first word. It stays whatever is written later,
  /// so that it can tell when somebody noted down what.
  DateTime? get writtenAt => switch (_named(writtenAtField)) {
    final text? => DateTime.tryParse('${text}Z'),
    null => null,
  };

  /// What stands for the page where there is no room for all of it.
  String get gist => DiaryQuestion.values
      .map((question) => answerTo(question).trim())
      .firstWhere((text) => text.isNotEmpty, orElse: () => '');

  bool get hasWords => gist.isNotEmpty || place.trim().isNotEmpty;

  /// A page without anything on it is not kept.
  bool get isEmpty => value.entries.every(
    (entry) => switch (entry) {
      MapEntry(key: _role || _date || writtenAtField) => true,
      MapEntry(value: null) => true,
      MapEntry(value: final String text) => text.trim().isEmpty,
      _ => false,
    },
  );

  /// The page with [fields] as they are now, each taken off where it is null or
  /// empty. The first word, mood or photo brings along the time, which is
  /// [now].
  DiaryPage edited(Map<String, Object?> fields, {required DateTime now}) {
    final next = {...value};
    for (final MapEntry(key: field, value: content) in fields.entries) {
      if (content == null || content == '') {
        next.remove(field);
      } else {
        next[field] = content;
      }
    }
    final page = DiaryPage._(next, role: role, day: day);
    if (page.writtenAt == null &&
        (page.hasWords || page.mood != null || page.photo != null)) {
      next[writtenAtField] = ServerValue.writeTime(
        now.copyWith(millisecond: 0, microsecond: 0),
      );
    }
    return page;
  }

  @override
  bool operator ==(Object other) =>
      other is DiaryPage && mapEquals(other.value, value);

  @override
  int get hashCode => Object.hash(role, day, value.length, gist);
}
