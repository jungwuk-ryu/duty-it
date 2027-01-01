import 'package:duty_it/app/core/candidacy/candidacy.dart';
import 'package:duty_it/app/core/candidacy/selection_schedule.dart';
import 'package:duty_it/app/core/utils/korean_particle.dart';

/// One stop on the way from applying to the last word.
typedef CandidacyStop = ({
  String label,
  SelectionDays? days,
  bool isOver,
  bool isNext,
});

/// Where an application stands on a day, and how that is said.
class CandidacyStanding {
  CandidacyStanding(this.candidacy, {required this.today, this.deadline});

  final Candidacy candidacy;
  final DateTime today;

  /// The last day to apply, where the posting names one.
  final DateTime? deadline;

  /// What they wait for: the first thing ahead with a day to it, or else just
  /// the first. Null while they get ready to apply, and once all is over.
  late final SelectionStep? next = () {
    if (!candidacy.hasApplied) return null;
    final ahead = SelectionStep.values.where(
      (step) => !candidacy.isOver(step, today),
    );
    return ahead
            .where((step) => candidacy.schedule[step] != null)
            .firstOrNull ??
        ahead.firstOrNull;
  }();

  bool get isDone => candidacy.hasApplied && next == null;

  SelectionDays? get _nextDays => switch (next) {
    final next? => candidacy.schedule[next],
    null when !candidacy.hasApplied && deadline != null => SelectionDays(
      deadline!,
    ),
    null => null,
  };

  /// How many days are left until something happens: 0 on the day itself, and
  /// while it lasts. Null where nobody knows, or it has gone by.
  int? get daysLeft {
    final days = _nextDays;
    if (days == null || days.last.isBefore(today)) return null;
    final left = days.first.difference(today).inDays;
    return left < 0 ? 0 : left;
  }

  /// What comes next and when, such as `내일 면접` or `서류 발표 10일 뒤`.
  String get words {
    final next = this.next;
    final name = next?.label ?? '마감';
    return switch (daysLeft) {
      null when next != null => '$name${KoreanParticle.object(name)} 기다려요',
      null when isDone => '모두 지났어요',
      null when deadline != null => '마감이 지났어요',
      null => '준비 중',
      0 when !_nextDays!.isOneDay => '$name 기간이에요',
      0 => '오늘 $name',
      1 => '내일 $name',
      final left => '$name $left일 뒤',
    };
  }

  /// The same beside the name of what comes next.
  String? get countdown => switch (daysLeft) {
    null => null,
    0 when !_nextDays!.isOneDay => '기간 중',
    0 => '오늘',
    1 => '내일',
    final left => '$left일 뒤',
  };

  /// How far along the [stops] they are: 0 at the first, and 1.5 halfway from
  /// the second to the third. It moves a little with every day where both ends
  /// have one.
  double get progress {
    if (!candidacy.hasApplied) return 0;
    final next = this.next;
    if (next == null) return SelectionStep.values.length.toDouble();
    final to = next.index + 1;
    if (daysLeft == 0) return to.toDouble();
    final behind = SelectionStep.values
        .take(next.index)
        .where((step) => candidacy.isOver(step, today))
        .lastOrNull;
    final from = behind == null ? 0 : behind.index + 1;
    final since = behind == null
        ? candidacy.appliedOn
        : candidacy.schedule[behind]?.last;
    final until = candidacy.schedule[next]?.first;
    final passed = since == null || until == null || !since.isBefore(until)
        ? .5
        : today.difference(since).inDays / until.difference(since).inDays;
    // Never on a stop they are not at.
    return from + (to - from) * passed.clamp(.12, .88);
  }

  /// The whole way, from applying on.
  List<CandidacyStop> get stops => [
    candidacy.hasApplied
        ? (
            label: '지원',
            days: SelectionDays(candidacy.appliedOn!),
            isOver: true,
            isNext: false,
          )
        : (
            label: '마감',
            days: deadline == null ? null : SelectionDays(deadline!),
            isOver: false,
            isNext: true,
          ),
    for (final step in SelectionStep.values)
      (
        label: step.label,
        days: candidacy.schedule[step],
        isOver: candidacy.hasApplied && candidacy.isOver(step, today),
        isNext: step == next,
      ),
  ];

  /// What happens first comes first. Then follow those without a day to go by,
  /// and those that are over.
  static int compare(CandidacyStanding a, CandidacyStanding b) {
    int rank(CandidacyStanding each) =>
        each.daysLeft != null ? 0 : (each.isDone ? 2 : 1);
    final byRank = rank(a).compareTo(rank(b));
    if (byRank != 0) return byRank;
    final byDay = (a.daysLeft ?? 0).compareTo(b.daysLeft ?? 0);
    return byDay != 0
        ? byDay
        : a.candidacy.postingId.compareTo(b.candidacy.postingId);
  }
}
