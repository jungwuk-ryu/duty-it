import 'package:duty_it/app/core/diary/diary_page.dart';

/// What two phones wrote for one day, put together so that no word of it is
/// lost. A line that was taken out may come back that way; one that was written
/// never goes missing.
class MergedPage {
  const MergedPage._(this.page, {this.isJoined = false, this.otherPhoto});

  /// Null where both have taken the page out.
  final DiaryPage? page;

  /// Whether lines of the one stand below those of the other now, which only a
  /// person can put in order.
  final bool isJoined;

  /// The photo of this phone where the other one's took its place. The person
  /// is asked which one stays.
  final String? otherPhoto;

  /// [theirs] came from the account, [mine] is on this phone and was not sent
  /// yet.
  static MergedPage of({required DiaryPage? theirs, required DiaryPage? mine}) {
    if (theirs == null || mine == null) return MergedPage._(theirs ?? mine);

    var isJoined = false;
    final value = {...theirs.value, ...mine.value};
    for (final question in DiaryQuestion.values) {
      final (:text, isJoined: joins) = _join(
        theirs.answerTo(question),
        mine.answerTo(question),
      );
      isJoined |= joins;
      if (text.isNotEmpty) value[question.name] = text;
    }

    // The first word counts, whoever wrote it.
    if ((theirs.writtenAt, mine.writtenAt) case (final before?, final after?)
        when before.isBefore(after)) {
      value[DiaryPage.writtenAtField] = theirs.value[DiaryPage.writtenAtField];
    }

    final (received, own) = (theirs.photo, mine.photo);
    final differ = received != null && own != null && received != own;
    if (differ) value[DiaryPage.photoField] = received;

    return MergedPage._(
      DiaryPage.fromValue(value),
      isJoined: isJoined,
      otherPhoto: differ ? own : null,
    );
  }

  static ({String text, bool isJoined}) _join(String theirs, String mine) {
    final (received, own) = (_linesOf(theirs), _linesOf(mine));
    if (_isWithin(received, own)) return (text: mine, isJoined: false);
    final known = {for (final line in received) line.trim()};
    final missing = own.where((line) => !known.contains(line.trim()));
    if (missing.isEmpty) return (text: theirs, isJoined: false);
    return (text: [...received, ...missing].join('\n'), isJoined: true);
  }

  static List<String> _linesOf(String text) =>
      text.trim().isEmpty ? const [] : text.split('\n');

  /// Whether all of [part] is in [whole], in this order. Spaces that nobody
  /// sees make no line another one.
  static bool _isWithin(List<String> part, List<String> whole) {
    final rest = whole.iterator;
    return part.every((line) {
      while (rest.moveNext()) {
        if (rest.current.trim() == line.trim()) return true;
      }
      return false;
    });
  }
}
