import 'dart:math' as math;

import 'package:duty_it/app/core/decor/day_plans.dart';
import 'package:duty_it/app/core/decor/decor.dart';
import 'package:duty_it/app/core/decor/decor_item.dart';
import 'package:duty_it/app/core/decor/decor_tape.dart';
import 'package:duty_it/app/core/duty/duty_roster.dart';
import 'package:duty_it/app/core/duty/duty_type.dart';
import 'package:duty_it/app/core/utils/korean_holidays.dart';
import 'package:flutter/foundation.dart';

/// An item that goes with a day, and what about the day it goes with.
typedef DecorIdea = ({DecorItem item, String reason});

/// What a month could be decorated with at once.
typedef MonthIdeas = ({
  Map<DateTime, DecorItem> items,
  Map<DateTime, DecorTape> tapes,
});

/// Items to put on a day, from what is on and how it is worked.
@immutable
class DecorIdeas {
  const DecorIdeas({this.roster, required this.plansOn, this.friendOffOn});

  /// Null for people without one.
  final DutyRoster? roster;
  final List<DayPlan> Function(DateTime day) plansOn;

  /// A friend who has all of a day off too.
  final String? Function(DateTime day)? friendOffOn;

  /// So many are offered, filled up with what is used most.
  static const most = 9;
  static const _usual = [
    DecorItem.kong,
    DecorItem.heart,
    DecorItem.star,
    DecorItem.coffee,
    DecorItem.cake,
    DecorItem.moon,
  ];

  /// What goes with any day of its season.
  static const _ofSeason = {
    DecorPack.spring: [
      DecorItem.springKong,
      DecorItem.cherryBlossom,
      DecorItem.tulip,
    ],
    DecorPack.summer: [
      DecorItem.summerKong,
      DecorItem.watermelon,
      DecorItem.icePop,
    ],
    DecorPack.autumn: [
      DecorItem.autumnKong,
      DecorItem.mapleLeaf,
      DecorItem.pumpkin,
    ],
    DecorPack.winter: [DecorItem.snowman, DecorItem.cocoa, DecorItem.mitten],
  };

  /// So many days off in a row are worth a mark.
  static const _longBreak = 3;

  static final _words = [
    (RegExp('치과'), DecorItem.tooth),
    (RegExp('브런치|카페|커피'), DecorItem.coffee),
    (RegExp('세미나|교육|학회|학술|워크숍|시험|고사'), DecorItem.book),
    (RegExp('디너|파티|송년|모임|생일'), DecorItem.party),
    (RegExp('봉사|헌혈'), DecorItem.heart),
    (RegExp('여행'), DecorItem.bag),
    (RegExp('제야|종소리'), DecorItem.bell),
    (RegExp('소풍|피크닉'), DecorItem.picnicBasket),
    (RegExp('벚꽃|꽃구경|꽃놀이'), DecorItem.cherryBlossom),
    (RegExp('단풍'), DecorItem.mapleLeaf),
    (RegExp('바다|해수욕|물놀이|수영'), DecorItem.shell),
  ];

  static const _holidays = {
    '성탄절': [DecorItem.gift, DecorItem.tree],
    '신정': [DecorItem.sunrise],
    '추석': [DecorItem.songpyeon],
  };

  /// What goes with [day], the closest first.
  List<DecorIdea> on(DateTime day) {
    final ideas = <DecorIdea>[];
    void add(DecorItem item, String reason) {
      if (ideas.any((idea) => idea.item == item)) return;
      ideas.add((item: item, reason: reason));
    }

    for (final (:kind, :title) in plansOn(day)) {
      if (kind == PlanKind.firstDay) add(DecorItem.stethoscope, title);
      if (kind == PlanKind.interview || kind == PlanKind.result) {
        add(DecorItem.star, title);
      }
      if (kind != PlanKind.appointment && kind != PlanKind.event) continue;
      for (final (words, item) in _words) {
        if (words.hasMatch(title)) add(item, title);
      }
    }
    if (KoreanHolidays.nameOf(day) case final holiday?) {
      for (final item in _holidays[holiday] ?? const <DecorItem>[]) {
        add(item, holiday);
      }
    }
    if (roster case final roster?) {
      if (roster.isRecovery(day)) add(DecorItem.moon, '나이트 회복일');
      final run = roster.offRun(day);
      if (run.index == 1 && run.length >= _longBreak) {
        // What came before a roster begins, nobody knows.
        final starts = roster.typeOn(DutyRoster.dayAfter(day, -1)) != null;
        add(DecorItem.bag, '${run.length}연오프${starts ? ' 시작' : ''}');
      }
      if (roster.isOff(day)) {
        if (friendOffOn?.call(day) case final friend?) {
          add(DecorItem.heart, '$friend님과 같이 쉬는 날');
        }
      }
      if (roster.typeOn(day) case final type?
          when type.isShift || type.kind == DutyKind.call) {
        add(DecorItem.kong, '${type.name} 날');
      }
    }
    return ideas;
  }

  /// What to offer for [day], which has [ideas].
  static List<DecorItem> offered(List<DecorIdea> ideas, DateTime day) => {
    for (final idea in ideas) idea.item,
    ..._usual,
    ..._ofSeason[DecorPack.seasonOf(day)]!,
  }.take(most).toList();

  /// Why these, in a few words. Null where nothing about the day speaks for
  /// any.
  static String? reasonsOf(List<DecorIdea> ideas) => ideas.isEmpty
      ? null
      : {for (final idea in ideas) idea.reason}.take(2).join(' · ');

  /// Marks the days of [month] that have something to them, and long breaks
  /// with a tape. What is there already in [decor] stays as it is.
  MonthIdeas forMonth(DateTime month, Decor decor) {
    final items = <DateTime, DecorItem>{};
    final tapes = <DateTime, DecorTape>{};
    for (final day in DutyRoster.daysOf(month)) {
      if (!decor.items.containsKey(day)) {
        // Every day of work has one of those.
        final idea = on(day).where((idea) => idea.item != DecorItem.kong);
        if (idea.firstOrNull case final idea?) items[day] = idea.item;
      }
      if (roster?.offRun(day) case (index: 1, :final length)
          when length >= _longBreak) {
        final days = math.min(length, Decor.longestFrom(day));
        if (decor.tapeOver(day) == null && decor.roomFrom(day) >= days) {
          tapes[day] = DecorTape(
            patternCode: TapePattern.stripe.name,
            days: days,
          );
        }
      }
    }
    return (items: items, tapes: tapes);
  }

  /// How long a tape put on [day] is at first: as long as the same duty goes
  /// on, or an appointment of several days.
  int tapeLength(DateTime day, Decor decor) {
    final room = decor.roomFrom(day);
    var days = 1;
    if (roster case final roster?) {
      final duty = roster.typeOn(day)?.id;
      while (duty != null &&
          days < room &&
          roster.typeOn(DutyRoster.dayAfter(day, days))?.id == duty) {
        days++;
      }
    }
    if (days > 1) return days;
    for (final plan in plansOn(day)) {
      var length = 1;
      while (length < room &&
          plansOn(DutyRoster.dayAfter(day, length)).contains(plan)) {
        length++;
      }
      days = math.max(days, length);
    }
    return days;
  }
}
